import 'dart:async';
import '../dots.dart' show pigment;
import '../../mobile/m_kit.dart' show MenuDots, MRound, M, MGroup, MLabel, MPress;
import '../../mobile/m_sheet.dart' show showMActions, MAction;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../../app/shell.dart';
import '../kit.dart';
import '../stats/brush.dart';
import 'dot_matrix.dart';
import 'focus_art_clocks.dart';
import 'focus_faces.dart';
import 'focus_scene.dart' show SceneShade;
import 'focus_tasks.dart';
import '../../app/float_room.dart';
import '../../app/icons.dart';
import '../motion/calm_ticker.dart';
import '../pickers.dart';
import '../mascot.dart';
import '../../logic/flashcards.dart' show subjectSlug;
import '../../logic/focus_hint.dart';
import '../study/study_view.dart' show subjectIcon;
import '../../app/lang.dart';

enum FocusPhase { work, shortBreak, longBreak }

class FocusController extends ChangeNotifier {
  FocusController._();
  static final instance = FocusController._();

  bool stopwatch = false;
  FocusPhase phase = FocusPhase.work;
  bool running = false;
  int elapsed = 0;
  int cycle = 0;
  String? taskId;

  String? subjectId;
  String? topicId;

  DateTime? get startedAt => _startedAt;

  String? lastSession;
  DateTime? _startedAt;
  DateTime? _runSince;
  int _base = 0;
  Timer? _timer;
  AppLifecycleListener? _life;

  void _watchLife() {
    _life ??= AppLifecycleListener(onResume: () {
      if (running) _tick();
    });
  }

  AppState get _s => AppState.instance;
  int get workMin => _s.setting('pomoWork', 25);
  int get shortMin => _s.setting('pomoShort', 5);
  int get longMin => _s.setting('pomoLong', 15);
  int get longEvery => _s.setting('pomoLongEvery', 4);
  bool get strict => _s.setting('pomoStrict', false);
  bool get autoNext => _s.setting('pomoAuto', false);
  bool get keepAwake => _s.setting('pomoAwake', true);

  int get total => switch (phase) {
        FocusPhase.work => workMin * 60,
        FocusPhase.shortBreak => shortMin * 60,
        FocusPhase.longBreak => longMin * 60,
      };

  int get remaining => max(0, total - elapsed);
  double get progress => stopwatch ? (elapsed % 3600) / 3600 : (total == 0 ? 0 : elapsed / total);

  void start() {
    if (running) return;
    running = true;
    _startedAt ??= DateTime.now().subtract(Duration(seconds: elapsed));
    _base = elapsed;
    _runSince = DateTime.now();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    _watchLife();
    if (keepAwake) WakelockPlus.enable().catchError((_) {});
    _persist();
    notifyListeners();
  }

  void pause() {
    if (strict && phase == FocusPhase.work && !stopwatch) return;
    _sync();
    running = false;
    _timer?.cancel();
    WakelockPlus.disable().catchError((_) {});
    _persist();
    notifyListeners();
  }

  void reset() {
    _timer?.cancel();
    running = false;
    elapsed = 0;
    _base = 0;
    _runSince = null;
    _startedAt = null;
    WakelockPlus.disable().catchError((_) {});
    _persist();
    notifyListeners();
  }

  void _sync() {
    if (running && _runSince != null) elapsed = _base + DateTime.now().difference(_runSince!).inSeconds;
  }

  void _persist() {
    _s.setSetting('focusState', _encode());
  }

  String _encode() => [
        running ? 1 : 0,
        elapsed,
        _runSince?.toIso8601String() ?? '',
        _startedAt?.toIso8601String() ?? '',
        phase.index,
        cycle,
        stopwatch ? 1 : 0,
        taskId ?? '',
        '',
        subjectId ?? '',
        topicId ?? '',
      ].join('|');

  void restore() {
    final raw = _s.setting<String?>('focusState', null);
    if (raw == null) return;
    final p = raw.split('|');
    if (p.length < 9) return;
    elapsed = int.tryParse(p[1]) ?? 0;
    _startedAt = DateTime.tryParse(p[3]);
    phase = FocusPhase.values[(int.tryParse(p[4]) ?? 0).clamp(0, 2)];
    cycle = int.tryParse(p[5]) ?? 0;
    stopwatch = p[6] == '1';
    taskId = p[7].isEmpty ? null : p[7];
    subjectId = p.length < 11 || p[9].isEmpty ? null : p[9];
    topicId = p.length < 11 || p[10].isEmpty ? null : p[10];
    final since = DateTime.tryParse(p[2]);
    if (p[0] == '1' && since != null) {
      _base = elapsed;
      _runSince = since;
      running = true;
      _sync();
      if (!stopwatch && elapsed >= total) {
        running = false;
        elapsed = total;
        _advance(true);
        return;
      }
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
      _watchLife();
      if (keepAwake) WakelockPlus.enable().catchError((_) {});
    }
    notifyListeners();
  }

  void noteLast(String note) {
    final s = lastSession == null ? null : _s.sessions[lastSession];
    if (s != null) _s.updateSession(s, note: note);
  }

  void stop() {
    _sync();
    if (stopwatch && elapsed >= 60) _record(elapsed ~/ 60);
    if (!stopwatch && phase == FocusPhase.work && elapsed >= 60) _record(elapsed ~/ 60);
    reset();
  }

  void skip() {
    _sync();
    _timer?.cancel();
    running = false;
    _advance(false);
  }

  void setMode(bool sw) {
    if (running) return;
    stopwatch = sw;
    phase = FocusPhase.work;
    reset();
  }

  void setLength(int? minutes) {
    if (strict && running && !stopwatch) return;
    _sync();
    if (running) {
      _base = elapsed;
      _runSince = DateTime.now();
    }
    stopwatch = minutes == null;
    phase = FocusPhase.work;
    if (minutes != null) _s.setSetting('pomoWork', minutes);
    _persist();
    notifyListeners();
  }

  void setTask(String? id) {
    if (id != null && id != taskId) {
      final tags = _s.tasks[id]?.tags ?? const <String>[];
      subjectId = Vault.instance.subjects.values.where((x) => tags.contains(subjectSlug(x))).firstOrNull?.id;
      topicId = null;
    }
    taskId = id;
    _persist();
    notifyListeners();
  }

  void setStudy(String? subject, {String? topic}) {
    subjectId = subject;
    topicId = subject == null ? null : topic;
    taskId = null;
    _persist();
    notifyListeners();
  }

  void _tick() {
    final before = elapsed;
    _sync();
    if (elapsed == before) return;
    if (!stopwatch && elapsed >= total) {
      _timer?.cancel();
      running = false;
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      _advance(true);
      return;
    }
    notifyListeners();
  }

  void _record(int minutes) {
    final s = FocusSession(id: newId(), start: _startedAt ?? DateTime.now(), minutes: minutes, taskId: taskId, subjectId: subjectId, topicId: topicId);
    _s.addSession(s);
    lastSession = s.id;
    final sub = subjectId == null ? null : Vault.instance.subjects[subjectId];
    if (sub != null) {
      final k = dayKey(DateTime.now());
      sub.log[k] = (sub.log[k] ?? 0) + minutes;
      Vault.instance.saveSubject(sub);
    }
  }

  int doneCount = 0;

  void _advance(bool finished) {
    if (finished) doneCount++;
    if (phase == FocusPhase.work) {
      if (finished) _record(workMin);
      cycle++;
      phase = cycle % longEvery == 0 ? FocusPhase.longBreak : FocusPhase.shortBreak;
    } else {
      phase = FocusPhase.work;
    }
    elapsed = 0;
    _base = 0;
    _runSince = null;
    _startedAt = null;
    WakelockPlus.disable().catchError((_) {});
    _persist();
    notifyListeners();
    if (autoNext && finished) start();
  }
}

String? sessionTitle(FocusSession x) {
  final s = AppState.instance;
  if (x.taskId != null) return s.tasks[x.taskId]?.title ?? tr('Task deleted', 'Tarea borrada');
  final sub = x.subjectId == null ? null : Vault.instance.subjects[x.subjectId];
  if (sub != null) {
    final t = sub.topics.where((t) => t.id == x.topicId).firstOrNull;
    return t == null ? sub.name : '${sub.name} · ${t.name}';
  }
  return null;
}

String _clock(int secs) {
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final s = secs % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < text.length; i++)
        ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: spring,
            switchOutCurve: Mo.exit,
            transitionBuilder: (child, a) {
              final incoming = child.key == ValueKey('$i${text[i]}');
              return SlideTransition(
                position: Tween(begin: Offset(0, incoming ? .55 : -.55), end: Offset.zero).animate(a),
                child: FadeTransition(opacity: a, child: child),
              );
            },
            child: Text(text[i], key: ValueKey('$i${text[i]}'), style: style),
          ),
        ),
    ]);
  }
}

Future<bool> mayFinish(BuildContext context) async {
  final f = FocusController.instance;
  if (!(f.running && f.strict && f.phase == FocusPhase.work && !f.stopwatch)) return true;
  return confirmSq(context, tr('Finish now?', '¿Terminar ya?'), tr('You chose not to pause. What you have done so far is saved.', 'Elegiste no hacer pausas. Lo que llevas hecho se guarda.'), ok: tr('Finish', 'Terminar'));
}

class DotProgress extends StatefulWidget {
  const DotProgress({super.key, required this.value, required this.color, required this.count, required this.running, this.ghost, this.spread = false});
  final bool spread;
  final Color? ghost;
  final double value;
  final Color color;
  final int count;
  final bool running;

  @override
  State<DotProgress> createState() => _DotProgressState();
}

class _DotProgressState extends State<DotProgress> {
  final _blink = ValueNotifier<double>(0);
  late final _beat = CalmTicker((e) {
    final k = e.inMilliseconds / 900 % 2;
    _blink.value = k > 1 ? 2 - k : k;
  });

  @override
  void initState() {
    super.initState();
    if (widget.running && !AppState.instance.reduceMotion) _beat.start();
  }

  @override
  void didUpdateWidget(DotProgress old) {
    super.didUpdateWidget(old);
    if (widget.running && !AppState.instance.reduceMotion && !_beat.isActive) _beat.start();
    if (!widget.running && _beat.isActive) _beat.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _beat.awake = TickerMode.valuesOf(context).enabled;
  }

  @override
  void dispose() {
    _beat.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filled = (widget.value.clamp(0.0, 1.0) * widget.count).floor();
    return AnimatedBuilder(
      animation: _blink,
      builder: (_, __) => Row(mainAxisSize: widget.spread ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: widget.spread ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start, children: [
        for (var i = 0; i < widget.count; i++)
          AnimatedContainer(
            duration: Mo.base,
            curve: Mo.ease,
            width: 7,
            height: i < filled ? 7 : (i == filled && widget.running ? 7 : 5),
            margin: EdgeInsets.symmetric(horizontal: widget.spread ? 0 : 2.5),
            decoration: BoxDecoration(
              color: i < filled
                  ? widget.color
                  : i == filled && widget.running
                      ? widget.color.withValues(alpha: .25 + .6 * _blink.value)
                      : widget.ghost ?? C.ghost.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
      ]),
    );
  }
}

Color phaseColor(FocusController f, Tq tq) => switch (f.phase) {
      FocusPhase.work => tq.accent,
      FocusPhase.shortBreak => pigment(C.teal),
      FocusPhase.longBreak => pigment(C.blue),
    };

String phaseLabel(FocusController f) => f.stopwatch
    ? tr('Stopwatch', 'Cronómetro')
    : switch (f.phase) {
        FocusPhase.work => tr('Focus · ${f.cycle % f.longEvery + 1} of ${f.longEvery}', 'Concentración · ${f.cycle % f.longEvery + 1} de ${f.longEvery}'),
        FocusPhase.shortBreak => tr('Break', 'Descanso'),
        FocusPhase.longBreak => tr('Long break', 'Descanso largo'),
      };

class FocusView extends StatelessWidget {
  const FocusView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final f = FocusController.instance;
    context.select<FocusController, Object>((x) => (x.running, x.phase, x.stopwatch, x.cycle, x.taskId, x.subjectId, x.topicId, x.lastSession, x.elapsed > 0));
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final ink = FocusInk.of(s);
    final scene = ink.scene;
    final color = ink.live(phaseColor(f, tq));
    final today = dateOnly(DateTime.now());
    final todaySessions = s.sessions.values.where((x) => dateOnly(x.start) == today).toList();
    final todayMin = todaySessions.fold<int>(0, (a, b) => a + b.minutes);
    final goal = s.setting('focusGoal', 120);
    final task = f.taskId == null ? null : s.tasks[f.taskId];
    final sub = f.subjectId == null ? null : context.watch<Vault>().subjects[f.subjectId];
    final topic = sub?.topics.where((t) => t.id == f.topicId).firstOrNull;
    final last = f.lastSession == null ? null : s.sessions[f.lastSession];
    final justDone = last != null && DateTime.now().difference(last.start.add(Duration(minutes: last.minutes))).inMinutes < 15;
    final askNote = justDone && last.note.isEmpty;
    final resting = !f.stopwatch && f.phase != FocusPhase.work;
    final started = f.elapsed > 0 || f.running;
    final cycles = f.longEvery;
    final hint = started || resting || task != null || sub != null ? null : focusHint(s, context.watch<Vault>(), DateTime.now());

    return LayoutBuilder(builder: (context, c) {
      final dots = ((c.maxWidth - 60) / 12).floor().clamp(12, 56);
      final bar = Row(children: [
        if (onMenu != null) ...[MenuDots(onTap: onMenu), const SizedBox(width: Sp.sm)],
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Opacity(
              opacity: f.running && !scene ? .5 : 1,
              child: PillTabs<bool>(
                items: [PillTab(false, 'Pomodoro', Ic.timer), PillTab(true, tr('Stopwatch', 'Cronómetro'), Ic.clock)],
                value: f.stopwatch,
                onChanged: (v) {
                  if (!f.running) f.setMode(v);
                },
              ),
            ),
          ),
        ),
        const SizedBox(width: Sp.sm),
        if (c.maxWidth < 600) ...[
          MRound(Ic.maximize2, tip: tr('Only the clock', 'Solo el reloj'), onTap: () => openZen(context)),
          const SizedBox(width: Sp.sm),
          MRound(
            Ic.slidersHorizontal,
            tip: tr('Options', 'Opciones'),
            onTap: () async {
              final v = await showMActions<String>(context, [
                MAction('look', tr('Clock and background', 'Reloj y fondo'), icon: Ic.palette),
                MAction('settings', tr('Settings and log', 'Ajustes y registro'), icon: Ic.slidersHorizontal),
                MAction('turn', tr('Turn the screen', 'Girar la pantalla'), icon: Ic.turnPhone, group: 1),
              ]);
              if (!context.mounted) return;
              if (v == 'look') editFocusLook(context);
              if (v == 'settings') _settingsSheet(context);
              if (v == 'turn') openZen(context, turned: true);
            },
          ),
        ] else
        AnimatedContainer(
          duration: Mo.base,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: scene ? const Color(0x73000000) : Colors.transparent, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _LookButton(scene: scene, words: c.maxWidth >= 680, onTap: () => editFocusLook(context)),
            const SizedBox(width: Sp.xs),
            IconBtn(Ic.slidersHorizontal, tip: tr('Settings and log', 'Ajustes y registro'), color: scene ? Colors.white : null, onTap: () => _settingsSheet(context)),
            const SizedBox(width: Sp.xs),
            IconBtn(Ic.maximize2, tip: tr('Zen mode', 'Modo Zen'), color: scene ? Colors.white : null, onTap: () => openZen(context)),
            if (c.maxWidth >= 760) ...[
              const SizedBox(width: Sp.xs),
              IconBtn(Ic.listChecks, tip: focusTasksOpen(s) ? tr('Hide tasks', 'Ocultar tareas') : tr('Show your tasks', 'Ver tus tareas'), on: focusTasksOpen(s), color: scene ? Colors.white : null, onTap: () => s.setSetting('focusTasksPanel', !focusTasksOpen(s))),
            ],
          ]),
        ),
      ]);
      final panel = focusTasksOpen(s) && c.maxWidth >= 760;
      final flat = touchUI(context) && c.maxHeight < 500;
      final low = !flat && c.maxWidth < 600 && c.maxHeight < 700;
      final up = MediaQuery.sizeOf(context).width < 600 ? TopRoom.of(context) : 0.0;
      final stage = Stack(clipBehavior: up > 0 ? Clip.none : Clip.hardEdge, children: [
        Positioned.fill(top: -up, child: GestureDetector(behavior: HitTestBehavior.opaque, onDoubleTap: () => openZen(context), child: scene && up > 0 ? AnnotatedRegion<SystemUiOverlayStyle>(value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent), child: const FocusBackdrop()) : const FocusBackdrop())),
        Positioned(
          top: c.maxWidth < 600 ? M.top : Sp.lg,
          left: c.maxWidth < 600 ? M.side : Sp.xl + 2,
          right: c.maxWidth < 600 ? M.side : Sp.xl + 2,
          child: DragArea(child: bar),
        ),
        Center(
          child: SingleChildScrollView(
            hitTestBehavior: HitTestBehavior.deferToChild,
            padding: EdgeInsets.fromLTRB(Sp.xl, flat ? 26 : (low ? 56 : 72), panel ? 360 : Sp.xl, flat || low ? 104 : Sp.x3),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SceneShade(child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!f.stopwatch) Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < cycles; i++)
                  AnimatedContainer(
                    duration: Mo.slow,
                    curve: Mo.ease,
                    width: i == f.cycle % cycles && !f.stopwatch ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i < f.cycle % cycles ? color : (i == f.cycle % cycles ? color.withValues(alpha: .7) : (scene ? ink.ghost : C.ghost)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
              const SizedBox(height: Sp.md),
              AnimatedSwitcher(
                duration: springMs,
                child: Text(phaseLabel(f),
                    key: ValueKey(phaseLabel(f)),
                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, letterSpacing: .2, color: scene ? ink.muted : tq.muted)),
              ),
              ])),
              SizedBox(height: flat ? Sp.sm : (low ? Sp.md : Sp.xl)),
              GestureDetector(
                onDoubleTap: () {
                  if (f.running && f.strict && f.phase == FocusPhase.work && !f.stopwatch) return;
                  haptic(true);
                  f.running ? f.pause() : f.start();
                },
                child: RepaintBoundary(child: FocusClock(maxWidth: min(c.maxWidth - 48 - (panel ? 340 : 0), 620), maxHeight: flat ? (faceTells(focusFace(s)) ? 120 : 96) : max(hint == null ? 200 : 170, c.maxHeight - (faceTells(focusFace(s)) ? 500 : 530) - (hint == null ? 0 : 52)), dots: dots, face: focusFace(s), ink: ink, tint: sub != null && f.phase == FocusPhase.work ? pigment(Color(sub.color)) : null)),
              ),
              SizedBox(height: flat ? Sp.sm : Sp.x2),
              Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                RoundGlass(icon: Ic.check, tip: tr('Finish', 'Terminar'), visible: started, onTap: () async => await mayFinish(context) ? f.stop() : null),
                const SizedBox(width: Sp.xl),
                PlayButton(f: f, color: color),
                const SizedBox(width: Sp.xl),
                RoundGlass(icon: Ic.skipForward, tip: tr('Skip', 'Saltar'), visible: !f.stopwatch && !(f.strict && f.running), onTap: f.skip),
              ]),
              const SizedBox(height: Sp.x2),
              if (resting && justDone) ...[SceneShade(key: ValueKey(last.id), child: _Finished(last, ink: ink)), const SizedBox(height: Sp.lg)],
              if (resting) SceneShade(child: _Rest(cycle: f.cycle, long: f.phase == FocusPhase.longBreak, ink: ink)),
              if (hint != null) ...[_HintPill(hint, onTap: () => _startHint(hint)), const SizedBox(height: Sp.sm)],
              if (!resting) Pressable(
                onTap: () => _pickTask(context),
                child: AnimatedContainer(
                  duration: Mo.base,
                  curve: Mo.ease,
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
                  decoration: BoxDecoration(
                    color: sub != null ? Color.alphaBlend(pigment(Color(sub.color)).withValues(alpha: .2), C.s4) : (task != null ? C.s7 : (C.light && MediaQuery.sizeOf(context).width < 600 ? M.card : C.fill)),
                    borderRadius: BorderRadius.circular(R.pill),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(sub != null ? subjectIcon(sub) : (task != null ? Ic.target : Ic.plus), size: 16, color: sub != null ? C.ink(pigment(Color(sub.color))) : (task != null ? C.text : C.faint)),
                    const SizedBox(width: Sp.sm),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: min(320, max(80, c.maxWidth - 120))),
                      child: Text(task?.title ?? (sub == null ? tr('What are you working on?', '¿En qué vas a trabajar?') : (topic == null ? sub.name : '${sub.name} · ${topic.name}')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: task != null || sub != null ? C.text : C.muted)),
                    ),
                  ]),
                ),
              ),
              if (askNote) ...[
                const SizedBox(height: Sp.sm),
                Btn(resting ? tr('Add a note', 'Añadir una nota') : tr('${last.minutes} min session saved · Add note', 'Sesión de ${last.minutes} min guardada · Añadir nota'), icon: Ic.pencilLine, ghost: !scene, dense: true, onTap: () => _noteLast(context)),
              ],
              SizedBox(height: low ? Sp.sm : Sp.xl),
              SceneShade(child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!flat && todaySessions.isNotEmpty) SizedBox(width: min(c.maxWidth - 72 - (panel ? 340 : 0), 420), child: _DaySessions(todaySessions, ink: ink)),
              Hover(
                onTap: () => _settingsSheet(context),
                r: R.md,
                padding: const EdgeInsets.symmetric(horizontal: Sp.md, vertical: Sp.sm),
                builder: (_) => Text.rich(
                  TextSpan(children: [
                    TextSpan(text: tr('Today ', 'Hoy llevas '), style: TextStyle(color: ink.faint)),
                    TextSpan(text: studyTime(todayMin)),
                    TextSpan(text: tr(' of ${studyTime(goal)}', ' de ${studyTime(goal)}'), style: TextStyle(color: ink.faint)),
                    if (todaySessions.isNotEmpty) ...[
                      TextSpan(text: '  ·  ', style: TextStyle(color: ink.faint)),
                      TextSpan(text: tr('${todaySessions.length} ${todaySessions.length == 1 ? 'session' : 'sessions'}', '${todaySessions.length} ${todaySessions.length == 1 ? 'sesión' : 'sesiones'}')),
                    ],
                  ]),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: ink.text, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ),
              ])),
            ]),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !panel,
            child: AnimatedSlide(
              duration: Mo.panel,
              curve: Mo.settle,
              offset: panel ? Offset.zero : const Offset(1.05, 0),
              child: AnimatedOpacity(
                duration: Mo.base,
                opacity: panel ? 1 : 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 60, Sp.md, Sp.md),
                  child: Container(
                    width: 330,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: scene ? C.s3.withValues(alpha: C.light ? .95 : .86) : (C.light ? C.s4 : C.s3),
                      borderRadius: BorderRadius.circular(R.lg),
                      border: Border.all(color: C.line),
                      boxShadow: kDepth,
                    ),
                    child: const FocusTasksPanel(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);
      return FocusSceneScope(child: stage);
    });
  }

  Future<void> _settingsSheet(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _FocusSettingsPage(onEdit: _editSession)));
    }
    final wide = MediaQuery.sizeOf(context).width >= 860;
    return showSqDialog(
      context,
      width: wide ? 820 : 520,
      builder: (ctx) {
        final s = ctx.watch<AppState>();
        final today = dateOnly(DateTime.now());
        final list = s.sessions.values.where((x) => !x.start.isBefore(addDays(today, -6))).toList()..sort((a, b) => b.start.compareTo(a.start));
        final week = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
        final perDay = [for (final d in week) s.focusMinutesOn(d)];
        final peak = perDay.fold<int>(1, max);
        final weekTotal = perDay.fold<int>(0, (a, b) => a + b);
        Widget title(String t, String sub, {Widget? trailing}) => Padding(
              padding: const EdgeInsets.only(bottom: Sp.md),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                  ]),
                ),
                if (trailing != null) trailing,
              ]),
            );
        final chart = Container(
          padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.sm),
          decoration: BoxDecoration(color: C.light ? C.s3 : C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
          child: SizedBox(
            height: 104,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Tooltip(
                    message: '${perDay[i]} min',
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text(perDay[i] == 0 ? '' : '${perDay[i]}', style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                      const SizedBox(height: 3),
                      TweenAnimationBuilder<double>(
                        tween: Tween(end: perDay[i] / peak),
                        duration: const Duration(milliseconds: 500),
                        curve: Mo.settle,
                        builder: (_, v, _) => Container(
                          height: 60 * v + 3,
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(color: week[i] == today ? C.text : C.picked, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(weekdayShort[week[i].weekday - 1], style: TextStyle(fontSize: Fs.xs, fontWeight: week[i] == today ? FontWeight.w600 : FontWeight.w500, color: week[i] == today ? C.text : C.faint)),
                    ]),
                  ),
                ),
            ]),
          ),
        );
        final log = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final x in list)
            Hover(
              onTap: () => _editSession(ctx, x),
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
              r: R.sm,
              builder: (h) => Padding(
                padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                child: Row(children: [
                  _SessionIcon(x, size: 16),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(sessionTitle(x) ?? tr('Free session', 'Sesión libre'),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
                      const SizedBox(height: 2),
                      Text('${DateFormat('EEE d, $hourFmt', Lang.code).format(x.start)}${x.note.isEmpty ? '' : ' · ${x.note}'}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                    ]),
                  ),
                  Text('${x.minutes} min', style: TextStyle(fontSize: Fs.sm, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
                  Opacity(
                    opacity: h || _touch(ctx) ? 1 : 0,
                    child: IconBtn(Ic.x, size: _touch(ctx) ? 40 : 28, iconSize: 14, tip: tr('Delete session', 'Borrar sesión'), onTap: () {
                      s.deleteSession(x);
                      toast(ctx, tr('Session deleted', 'Sesión borrada'), many: (n) => n == 1 ? tr('Session deleted', 'Sesión borrada') : tr('$n sessions deleted', '$n sesiones borradas'), undo: true);
                    }),
                  ),
                ]),
              ),
            ),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: Sp.xl, horizontal: Sp.lg),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
              child: Column(children: [
                Icon(Ic.hourglass, size: 20, color: C.faint),
                SizedBox(height: Sp.sm),
                Text(tr('No sessions yet', 'Aún sin sesiones'), style: TextStyle(color: C.text2, fontSize: Fs.md, fontWeight: FontWeight.w500)),
                SizedBox(height: 2),
                Text(tr('Start a Pomodoro and it\'ll show up here.', 'Empieza un Pomodoro y aparecerá aquí.'), textAlign: TextAlign.center, style: TextStyle(color: C.faint, fontSize: Fs.sm)),
              ]),
            ),
        ]);
        final left = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title(tr('Settings', 'Ajustes'), tr('Durations and how the timer behaves.', 'Duraciones y cómo se comporta el temporizador.')),
          _Settings(f: FocusController.instance),
        ]);
        final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          title(tr('Last 7 days', 'Últimos 7 días'), tr('${weekTotal ~/ 60}h ${(weekTotal % 60).toString().padLeft(2, '0')}m in total', '${weekTotal ~/ 60}h ${(weekTotal % 60).toString().padLeft(2, '0')}m en total')),
          chart,
          const SizedBox(height: Sp.xl),
          title(tr('Log', 'Registro'), tr('${list.length} ${list.length == 1 ? 'session' : 'sessions'} this week', '${list.length} ${list.length == 1 ? 'sesión' : 'sesiones'} esta semana'),
              trailing: Btn(tr('Add session', 'Añadir sesión'), icon: Ic.plus, ghost: true, dense: true, onTap: () => _editSession(ctx, null))),
          log,
        ]);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .82),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Sp.xl),
            child: wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: left),
                    const SizedBox(width: Sp.xl),
                    Expanded(child: right),
                  ])
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, const SizedBox(height: Sp.xl), right]),
          ),
        );
      },
    );
  }

  static Future<String?> _pickFrom(BuildContext context, String title, List<(String, String, Color?)> items) {
    if (touchUI(context)) {
      return showMActions<String>(context, [
        for (final (id, name, color) in items)
          MAction(id, name, icon: id.isEmpty ? Ic.ban : Ic.circleDashed, color: id.isEmpty ? null : color, group: id.isEmpty ? 0 : 1),
      ], title: title);
    }
    return showSqDialog<String>(
      context,
      width: 420,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.xl, Sp.md, Sp.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
            child: Text(title, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .55),
            child: ListView(shrinkWrap: true, children: [
              for (final (id, name, color) in items)
                Hover(
                  onTap: () => Navigator.pop(ctx, id),
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                  builder: (h) => SizedBox(
                    height: 38,
                    child: Row(children: [
                      SizedBox(
                        width: 16,
                        child: Center(
                          child: color == null
                              ? Icon(Ic.ban, size: 15, color: C.faint)
                              : Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                        ),
                      ),
                      const SizedBox(width: Sp.md),
                      Expanded(
                        child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: h ? C.text : C.text2)),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _noteLast(BuildContext context) async {
    final r = await askText(context, tr('What did you do?', '¿Qué has hecho?'), hint: tr('One line about this session', 'Una línea sobre esta sesión'), ok: tr('Save note', 'Guardar nota'));
    if (r != null) FocusController.instance.noteLast(r);
  }

  static Future<void> _editSession(BuildContext context, FocusSession? x) async {
    final s = AppState.instance;
    final minutes = TextEditingController(text: '${x?.minutes ?? 25}');
    final note = TextEditingController(text: x?.note ?? '');
    var start = x?.start ?? DateTime.now().subtract(const Duration(minutes: 25));
    final ok = await showSqDialog<bool>(
      context,
      width: 420,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(x == null ? tr('Add session', 'Añadir sesión') : tr('Edit session', 'Editar sesión'), style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            const SizedBox(height: Sp.lg),
            Align(
              alignment: Alignment.centerLeft,
              child: Btn(DateFormat(Lang.es ? "EEE d MMM, $hourFmt" : "EEE, MMM d, $hourFmt", Lang.code).format(start), icon: Ic.calendar, onTap: () async {
                final d = await pickDateSq(context: ctx, firstDate: DateTime(2000), lastDate: DateTime.now(), initialDate: start);
                if (d == null || !ctx.mounted) return;
                final t = await pickTimeSq(context: ctx, initialTime: TimeOfDay.fromDateTime(start));
                set(() => start = DateTime(d.year, d.month, d.day, t?.hour ?? start.hour, t?.minute ?? start.minute));
              }),
            ),
            const SizedBox(height: Sp.sm),
            Field(controller: minutes, hint: tr('Minutes', 'Minutos'), icon: Ic.timer),
            const SizedBox(height: Sp.sm),
            Field(controller: note, hint: tr('Note (optional)', 'Nota (opcional)'), icon: Ic.pencilLine),
            const SizedBox(height: Sp.xl),
            dialogActions(ctx, ok: tr('Save session', 'Guardar sesión'), onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    final m = int.tryParse(minutes.text.trim()) ?? 0;
    if (m <= 0) return;
    if (x == null) {
      s.addSession(FocusSession(id: newId(), start: start, minutes: m, note: note.text.trim(), taskId: FocusController.instance.taskId));
    } else {
      s.updateSession(x, minutes: m, note: note.text.trim(), start: start);
    }
  }

  static void _startHint(FocusHint h) {
    final f = FocusController.instance;
    haptic(true);
    h.task != null ? f.setTask(h.task!.id) : f.setStudy(h.subject!.id, topic: h.topic?.id);
    f.start();
  }

  Future<void> _pickTask(BuildContext context) async {
    final s = AppState.instance;
    final tasks = s.tasksFor(const Sel.smart(SmartList.all)).where((t) => t.isOpen).toList();
    final f = FocusController.instance;
    final subs = Vault.instance.subjects.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    final r = await _pickFrom(context, tr('What are you working on?', '¿En qué vas a trabajar?'), [
      ('', tr('Nothing in particular', 'Nada en concreto'), null),
      for (final x in subs) ('s:${x.id}', x.name, Color(x.color)),
      for (final t in tasks) (t.id, t.title, s.colorOf(t)),
    ]);
    if (r == null) return;
    if (r.isEmpty) {
      f.setStudy(null);
    } else if (r.startsWith('s:')) {
      f.setStudy(r.substring(2));
    } else {
      f.setTask(r);
    }
  }
}

class _LookButton extends StatelessWidget {
  const _LookButton({required this.scene, required this.words, required this.onTap});
  final bool scene, words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = tr('Clock and background', 'Reloj y fondo');
    if (!words) return IconBtn(Ic.palette, tip: label, color: scene ? Colors.white : null, onTap: onTap);
    return Hover(
      onTap: onTap,
      r: R.pill,
      padding: const EdgeInsets.symmetric(horizontal: Sp.md),
      builder: (h) {
        final c = scene ? Colors.white : (h ? C.text : C.text2);
        return SizedBox(
          height: 32,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Ic.palette, size: 16, color: c),
            const SizedBox(width: Sp.sm),
            Text(label, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: c)),
          ]),
        );
      },
    );
  }
}

class _HintPill extends StatelessWidget {
  const _HintPill(this.hint, {required this.onTap});
  final FocusHint hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Tooltip(
          message: hint.why,
          child: Pressable(
            onTap: onTap,
            child: Container(
              key: const ValueKey('focus-hint'),
              height: 44,
              constraints: BoxConstraints(maxWidth: min(420, c.maxWidth)),
              padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
              decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(R.pill)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(IcF.play, size: 14, color: C.text),
                const SizedBox(width: Sp.sm),
                Flexible(
                  child: Text(tr('Start with ${hint.title}', 'Empieza con ${hint.title}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _Finished extends StatelessWidget {
  const _Finished(this.x, {required this.ink});
  final FocusSession x;
  final FocusInk ink;

  @override
  Widget build(BuildContext context) {
    final n = (x.minutes / 5).ceil().clamp(1, 24);
    final what = sessionTitle(x);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      LayoutBuilder(builder: (context, c) => SizedBox(width: min(n * 31.0 - 3, min(300, c.maxWidth)), child: BrushBand(tones: List.filled(n, _DaySessions._tone(x)), height: 26, still: reduceMotion))),
      const SizedBox(height: Sp.md),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Text(
          what == null ? tr('${x.minutes} min done', '${x.minutes} min hechos') : tr('${x.minutes} min of $what done', '${x.minutes} min de $what hechos'),
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, letterSpacing: -.2, color: ink.text),
        ),
      ),
    ]);
  }
}

class _Rest extends StatelessWidget {
  const _Rest({required this.cycle, required this.long, required this.ink});
  final int cycle;
  final bool long;
  final FocusInk ink;

  @override
  Widget build(BuildContext context) {
    final ideas = long
        ? [tr('Go for a short walk, without your phone.', 'Date un paseo corto, sin el móvil.'), tr('Eat something and get some air.', 'Come algo y toma el aire.')]
        : [tr('Look at something far away for a while.', 'Mira un rato algo que esté lejos.'), tr('Get up and fill your glass of water.', 'Levántate y llena el vaso de agua.'), tr('Stretch your back and your hands.', 'Estira la espalda y las manos.')];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Text(ideas[cycle % ideas.length], textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: ink.muted)),
    );
  }
}

class _DaySessions extends StatelessWidget {
  const _DaySessions(this.list, {required this.ink});
  final List<FocusSession> list;
  final FocusInk ink;

  static double _h(DateTime d) => d.hour + d.minute / 60;

  static Color _tone(FocusSession x) {
    final s = AppState.instance;
    final sub = x.subjectId == null ? null : Vault.instance.subjects[x.subjectId];
    final t = x.taskId == null ? null : s.tasks[x.taskId];
    return pigment(sub != null ? Color(sub.color) : (t == null ? C.blue : s.colorOf(t)));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final now = _h(DateTime.now());
        final from = min(8.0, [now, for (final x in list) _h(x.start)].reduce(min).floorToDouble());
        final to = max(22.0, now.ceilToDouble());
        final u = c.maxWidth / (to - from);
        double x(double h) => (h - from) * u;
        return SizedBox(
          height: 44,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(left: 0, right: 0, top: 9, height: 2, child: DecoratedBox(decoration: BoxDecoration(color: ink.ghost, borderRadius: BorderRadius.circular(1)))),
            for (final (i, e) in list.indexed)
              Positioned(
                left: x(_h(e.start)),
                width: max(8, e.minutes / 60 * u),
                top: 1,
                height: 18,
                child: Tooltip(
                  message: '${sessionTitle(e) ?? tr('Free session', 'Sesión libre')} · ${fmtTime(e.start)} · ${e.minutes} min',
                  child: CustomPaint(painter: _DabPainter(_tone(e), i)),
                ),
              ),
            Positioned(left: x(now) - 1, top: -3, width: 2, height: 26, child: const DecoratedBox(decoration: BoxDecoration(color: Dk.red, borderRadius: BorderRadius.all(Radius.circular(1))))),
            for (var h = from.ceil(); h < to; h++)
              if (h % 2 == 0) Positioned(left: x(h.toDouble()), top: 27, child: Text('$h', style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: ink.faint, fontFeatures: const [FontFeature.tabularFigures()]))),
          ]),
        );
      });
}

class _DabPainter extends CustomPainter {
  const _DabPainter(this.color, this.seed);
  final Color color;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) => paintDab(canvas, Offset.zero & size, color, seed, across: true, radius: 5);

  @override
  bool shouldRepaint(_DabPainter o) => o.color != color;
}

class _SessionIcon extends StatelessWidget {
  const _SessionIcon(this.x, {required this.size});
  final FocusSession x;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sub = x.taskId != null || x.subjectId == null ? null : Vault.instance.subjects[x.subjectId];
    if (sub != null) return Icon(subjectIcon(sub), size: size, color: pigment(Color(sub.color)));
    return Icon(x.taskId != null ? Ic.squareCheck : Ic.timer, size: size, color: C.faint);
  }
}

String clockText(FocusController f) => _clock(f.stopwatch ? f.elapsed : f.remaining);

class ClockSpot extends StatefulWidget {
  const ClockSpot({super.key, required this.child});
  final Widget child;

  static _ClockSpotState? _now;

  static Rect? get rect {
    final s = _now;
    final b = s == null || !s.mounted ? null : s.context.findRenderObject();
    if (b is! RenderBox || !b.attached || !b.hasSize || b.size.isEmpty) return null;
    return MatrixUtils.transformRect(b.getTransformTo(null), Offset.zero & b.size);
  }

  @override
  State<ClockSpot> createState() => _ClockSpotState();
}

class _ClockSpotState extends State<ClockSpot> {
  @override
  void initState() {
    super.initState();
    ClockSpot._now = this;
  }

  @override
  void dispose() {
    if (ClockSpot._now == this) ClockSpot._now = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class FocusClock extends StatelessWidget {
  const FocusClock({super.key, required this.maxWidth, required this.dots, required this.face, this.maxHeight = double.infinity, this.zen = false, this.ink = const FocusInk(false), this.tint});
  final double maxWidth;

  final double maxHeight;

  final int dots;
  final String face;
  final bool zen;
  final FocusInk ink;

  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final t = tint;
    final color = t == null ? ink.live(phaseColor(f, Tq.of(context))) : (ink.scene ? t : C.tone(t));
    final on = ink.text;
    final text = _clock(f.stopwatch ? f.elapsed : f.remaining);
    final w = max(0.0, maxWidth);
    final pitch = min(zen ? 34.0 : 22.0, maxHeight / 7);
    final plain = zen ? 200.0 : 128.0;
    final bar = switch (face) {
      _ when faceTells(face) => 0.0,
      'cards' => CardsFace.inkWidth(text, w, maxHeight),
      'plain' => PlainFace.inkWidth(context, text, w, maxHeight, plain),
      _ => DotMatrixText.inkWidth(text, w, maxPitch: pitch),
    };
    Widget line(double room) => DotProgress(value: f.progress, color: color, ghost: ink.scene ? ink.ghost : null, count: min(dots, max(8, room ~/ 12)), running: f.running, spread: true);
    final body = Column(mainAxisSize: MainAxisSize.min, children: [
      ConstrainedBox(
        constraints: BoxConstraints(maxWidth: w),
        child: AnimatedSwitcher(
          duration: Mo.slow,
          child: KeyedSubtree(
            key: ValueKey(face),
            child: switch (face) {
              'brush' => BrushFace(text: text, progress: f.progress, color: color, on: on, track: on.withValues(alpha: ink.scene ? .2 : .09), size: min(min(w, zen ? 900 : 560), min(zen ? 640 : 380, maxHeight))),
              'cards' => CardsFace(text: text, dark: ink.scene || !C.light, limit: w, maxHeight: maxHeight),
              'plain' => PlainFace(text: text, on: on, size: plain, maxHeight: maxHeight),
              _ => DotMatrixText(text: text, on: on, shade: ink.scene, off: on.withValues(alpha: ink.scene ? .1 : (zen ? .08 : .06)), maxPitch: pitch),
            },
          ),
        ),
      ),
      if (!faceTells(face)) ...[
        SizedBox(height: zen ? 20 : Sp.xl),
        if (face == 'cards' && ink.scene)
          Container(
            width: bar,
            padding: EdgeInsets.symmetric(horizontal: bar * .035, vertical: Sp.sm),
            decoration: BoxDecoration(color: const Color(0xFF1E1E1E), borderRadius: BorderRadius.circular(R.pill)),
            child: line(bar * .93),
          )
        else
          SizedBox(width: bar, child: line(bar)),
      ],
    ]);
    return ClockSpot(child: face == 'cards' ? body : SceneShade(child: body));
  }
}

bool _touch(BuildContext context) => switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => true,
      _ => false,
    };

class RoundGlass extends StatelessWidget {
  const RoundGlass({super.key, required this.icon, required this.tip, required this.visible, required this.onTap});
  final IconData icon;
  final String tip;
  final bool visible;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: springMs,
      child: IgnorePointer(
        ignoring: !visible,
        child: Tooltip(
          message: tip,
          child: Hover(
            onTap: onTap,
            r: 26,
            color: C.s4,
            builder: (h) => Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: h ? C.lineStrong : C.line)),
              child: Icon(icon, size: 20, color: h ? C.text : C.text2),
            ),
          ),
        ),
      ),
    );
  }
}

class PlayButton extends StatelessWidget {
  const PlayButton({super.key, required this.f, required this.color});
  final FocusController f;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final locked = f.running && f.strict && f.phase == FocusPhase.work && !f.stopwatch;
    return Pressable(
      onTap: () {
        haptic(true);
        f.running ? f.pause() : f.start();
      },
      child: AnimatedContainer(
        duration: Mo.base,
        curve: Mo.ease,
        width: 76,
        height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          boxShadow: Sh.float,
        ),
        child: AnimatedSwitcher(
          duration: Mo.fast,
          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
          child: Padding(
            key: ValueKey('${f.running}$locked'),
            padding: EdgeInsets.only(left: !f.running && !locked ? 3 : 0),
            child: Icon(locked ? IcF.lock : (f.running ? IcF.pause : IcF.play), size: 28, color: onAccent(color)),
          ),
        ),
      ),
    );
  }
}

void openZen(BuildContext context, {bool turned = false}) {
  final phone = touchUI(context) && MediaQuery.sizeOf(context).shortestSide < 600;
  Navigator.of(context).push(PageRouteBuilder(
    opaque: true,
    transitionDuration: Mo.panel,
    reverseTransitionDuration: Mo.base,
    pageBuilder: (_, __, ___) => phone ? _ZenPhone(turned: turned) : const _Zen(),
    transitionsBuilder: (_, a, __, child) => FadeTransition(
      opacity: a,
      child: ScaleTransition(scale: Tween(begin: 1.02, end: 1.0).animate(CurvedAnimation(parent: a, curve: Mo.settle)), child: child),
    ),
  ));
}

class _ZenPhone extends StatefulWidget {
  const _ZenPhone({required this.turned});
  final bool turned;

  @override
  State<_ZenPhone> createState() => _ZenPhoneState();
}

class _ZenPhoneState extends State<_ZenPhone> {
  late bool _turned = widget.turned;
  bool _ui = true;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (_turned) _turn();
    if (FocusController.instance.running) WakelockPlus.enable().catchError((_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MascotStage.zen.value = true;
    });
    _wait();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _restore();
    WidgetsBinding.instance.addPostFrameCallback((_) => MascotStage.zen.value = false);
    super.dispose();
  }

  void _restore() {
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _turn() => SystemChrome.setPreferredOrientations(_turned ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight] : const [DeviceOrientation.portraitUp]);

  void _wait() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 4), () {
      if (mounted && FocusController.instance.running) setState(() => _ui = false);
    });
  }

  void _show([bool? on]) {
    setState(() => _ui = on ?? !_ui);
    if (_ui) _wait();
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final s = context.watch<AppState>();
    final tq = Tq.of(context), ink = FocusInk.of(s);
    final ui = _ui || !f.running;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _restore();
      },
      child: FocusSceneScope(
        child: Scaffold(
          backgroundColor: tq.dark ? C.bg : tq.bg,
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _show,
            child: LayoutBuilder(builder: (context, c) {
              final flat = c.maxWidth > c.maxHeight;
              final foot = flat ? 100.0 : 150.0;
              return Stack(children: [
                const Positioned.fill(child: FocusBackdrop()),
                Positioned.fill(
                  bottom: flat ? foot - Sp.md : 0,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: RepaintBoundary(
                        child: FocusClock(
                          maxWidth: flat ? min(c.maxWidth - 200, 760) : c.maxWidth - Sp.xl * 2,
                          maxHeight: max(60, flat ? c.maxHeight - foot - Sp.xl : c.maxHeight - foot * 2),
                          dots: flat ? 56 : 32,
                          face: focusFace(s),
                          zen: true,
                          ink: ink,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: flat ? Sp.lg : Sp.x3 + Sp.lg,
                  child: AnimatedOpacity(
                    opacity: ui ? 1 : 0,
                    duration: Mo.slow,
                    child: IgnorePointer(
                      ignoring: !ui,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        RoundGlass(
                          icon: Ic.rotateCcw,
                          tip: tr('Restart', 'Reiniciar'),
                          visible: true,
                          onTap: () {
                            haptic();
                            f.reset();
                            _show(true);
                          },
                        ),
                        const SizedBox(width: Sp.xl),
                        Listener(onPointerUp: (_) => _show(true), child: PlayButton(f: f, color: ink.live(phaseColor(f, tq)))),
                        const SizedBox(width: Sp.xl),
                        RoundGlass(
                          icon: Ic.turnPhone,
                          tip: tr('Turn the screen', 'Girar la pantalla'),
                          visible: true,
                          onTap: () {
                            _turned = !flat;
                            _turn();
                            _show(true);
                          },
                        ),
                      ]),
                    ),
                  ),
                ),
                Positioned(
                  top: Sp.xl,
                  right: Sp.xl,
                  child: AnimatedOpacity(
                    opacity: ui ? 1 : 0,
                    duration: Mo.slow,
                    child: IgnorePointer(ignoring: !ui, child: RoundGlass(icon: Ic.minimize2, tip: tr('Exit', 'Salir'), visible: true, onTap: () => Navigator.of(context).maybePop())),
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

class _Zen extends StatefulWidget {
  const _Zen();

  @override
  State<_Zen> createState() => _ZenState();
}

class _ZenState extends State<_Zen> {
  bool _ui = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) MascotStage.zen.value = true;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => MascotStage.zen.value = false);
    super.dispose();
  }

  static const _cardW = 300.0, _bottom = 48.0;

  static const _controls = _bottom + 76 + 48;

  Widget? _tasks(FocusController f, double maxHeight) {
    final s = context.watch<AppState>();
    final linked = f.taskId == null ? null : s.tasks[f.taskId];
    final rows = ((maxHeight - 46) / 40).floor().clamp(0, 6);
    final today = s.tasksFor(const Sel.smart(SmartList.today)).where((t) => t.shownOpen && t.id != linked?.id).take(max(0, linked == null ? rows : rows - 1)).toList();
    final list = [if (rows > 0) ?linked, ...today];
    if (list.isEmpty) return null;
    return Container(
      key: const ValueKey('zen-tasks'),
      width: _cardW,
      constraints: BoxConstraints(maxHeight: maxHeight),
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.sm),
      decoration: BoxDecoration(
        color: C.light ? C.s2.withValues(alpha: .94) : Colors.black.withValues(alpha: AppState.instance.setting<String>('focusBgScene', '').isEmpty ? .35 : .72),
        borderRadius: BorderRadius.circular(R.lg),
        border: Border.all(color: C.light ? C.line : Colors.white.withValues(alpha: .08)),
        boxShadow: C.light ? Sh.float : null,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(linked != null ? tr('Now', 'Ahora') : tr('For today', 'Para hoy'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
        ),
        for (final t in list)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1),
            child: Row(children: [
              CheckBurst(checked: !t.isOpen, size: 18, color: t.id == linked?.id ? phaseColor(f, Tq.of(context)) : C.muted, onTap: () {
                final was = t.isOpen;
                s.toggle(t);
                if (was) MascotCheer.fire();
              }),
              const SizedBox(width: 2),
              Expanded(
                child: Text(t.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Fs.sm, color: t.id == linked?.id ? C.text : C.text2, fontWeight: t.id == linked?.id ? FontWeight.w600 : FontWeight.w500)),
              ),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final tq = Tq.of(context);
    final glass = tq.glass;
    final s = context.watch<AppState>();
    final ink = FocusInk.of(s);
    final color = ink.live(phaseColor(f, tq));
    return FocusSceneScope(child: Scaffold(
      backgroundColor: glass ? Colors.transparent : (tq.dark ? C.bg : tq.bg),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop(),
          const SingleActivator(LogicalKeyboardKey.space): () => f.running ? f.pause() : f.start(),
        },
        child: Focus(
          autofocus: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _ui = !_ui),
            child: LayoutBuilder(builder: (context, c) {
              const lane = Sp.xl + _cardW + Sp.xl;
              final card = c.maxWidth >= 760 ? _tasks(f, max(0, c.maxHeight - _bottom - Sp.xl)) : null;
              final central = c.maxWidth - lane * 2 >= 560;
              final clockW = min(card == null ? c.maxWidth * .8 : c.maxWidth - (central ? lane * 2 : lane + Sp.x3), min(c.maxWidth * .8, 900.0));
              final top = (_controls - (800 - c.maxHeight)).clamp(Sp.x2, _controls);
              final shift = EdgeInsets.only(left: card != null && !central && _ui ? lane : 0);
              final glide = s.reduceMotion || card == null ? Duration.zero : Mo.panel;
              return Stack(children: [
                const Positioned.fill(child: FocusBackdrop()),
                if (glass && !ink.scene)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(colors: C.light ? [C.s2.withValues(alpha: .35), C.s2.withValues(alpha: .7)] : [Colors.black.withValues(alpha: .05), Colors.black.withValues(alpha: .5)], radius: 1.1),
                      ),
                    ),
                  ),
                AnimatedPadding(
                  duration: glide,
                  curve: Mo.settle,
                  padding: shift.copyWith(top: top, bottom: _controls),
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: Column(mainAxisSize: MainAxisSize.min, children: [
                      SceneShade(child: Text(phaseLabel(f), style: TextStyle(fontSize: Fs.sm, letterSpacing: .2, fontWeight: FontWeight.w500, color: ink.muted))),
                      const SizedBox(height: Sp.xl),
                      RepaintBoundary(
                        child: FocusClock(
                          maxWidth: clockW,
                          maxHeight: max(40, c.maxHeight - top - _controls - 84),
                          dots: 60,
                          face: focusFace(s),
                          zen: true,
                          ink: ink,
                        ),
                      ),
                    ])),
                  ),
                ),
                if (card != null)
                  Positioned(
                    left: Sp.xl,
                    bottom: _bottom,
                    child: AnimatedOpacity(
                      opacity: _ui ? 1 : 0,
                      duration: springMs,
                      child: IgnorePointer(ignoring: !_ui, child: card),
                    ),
                  ),
                AnimatedPositioned(
                  duration: glide,
                  curve: Mo.settle,
                  left: shift.left,
                  right: 0,
                  bottom: _bottom,
                  child: AnimatedOpacity(
                    opacity: _ui ? 1 : 0,
                    duration: springMs,
                    child: IgnorePointer(
                      ignoring: !_ui,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        RoundGlass(icon: Ic.minimize2, tip: tr('Exit', 'Salir'), visible: true, onTap: () => Navigator.of(context).maybePop()),
                        const SizedBox(width: Sp.xl),
                        Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                          PlayButton(f: f, color: color),
                          if (context.select<AppState, bool>((s) => s.setting('mascot', true)))
                            Positioned(
                              top: -40,
                              child: IgnorePointer(child: Mascot(mood: f.running ? TiqoMood.focus : TiqoMood.idle, size: 46)),
                            ),
                        ]),
                        const SizedBox(width: Sp.xl),
                        RoundGlass(icon: Ic.skipForward, tip: tr('Skip', 'Saltar'), visible: !f.stopwatch && !(f.strict && f.running), onTap: f.skip),
                      ]),
                    ),
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
    ));
  }
}

class _Settings extends StatelessWidget {
  const _Settings({required this.f});
  final FocusController f;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    Widget stepper(String label, String key, int value, int minV, int maxV, int step, [String unit = 'min']) => SizedBox(
          height: 40,
          child: Row(children: [
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, color: C.text))),
            IconBtn(Ic.minus, size: _touch(context) ? 40 : 28, iconSize: 14, tip: tr('Less', 'Menos'), onTap: value > minV && !f.running ? () => s.setSetting(key, value - step) : null),
            SizedBox(
              width: 62,
              child: Text(unit.isEmpty ? '$value' : '$value $unit', textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            IconBtn(Ic.plus, size: _touch(context) ? 40 : 28, iconSize: 14, tip: tr('More', 'Más'), onTap: value < maxV && !f.running ? () => s.setSetting(key, value + step) : null),
          ]),
        );
    Widget toggle(String label, bool v, ValueChanged<bool> on) => SizedBox(
          height: 40,
          child: Row(children: [
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, color: C.text))),
            Toggle(v, on),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xs, Sp.sm, Sp.xs),
      decoration: BoxDecoration(color: C.s4, borderRadius: BorderRadius.circular(R.md), border: Border.all(color: C.line)),
      child: Column(children: [
        if (f.running)
          Padding(
            padding: EdgeInsets.only(top: Sp.sm, bottom: Sp.xs, right: Sp.sm),
            child: Row(children: [
              Icon(Ic.info, size: 15, color: C.faint),
              SizedBox(width: Sp.sm),
              Expanded(child: Text(tr('Stop the timer to change the durations.', 'Para el temporizador para cambiar los tiempos.'), style: TextStyle(fontSize: Fs.sm, color: C.faint))),
            ]),
          ),
        stepper(tr('Focus', 'Concentración'), 'pomoWork', f.workMin, 5, 180, 5),
        stepper(tr('Short break', 'Descanso corto'), 'pomoShort', f.shortMin, 1, 30, 1),
        stepper(tr('Long break', 'Descanso largo'), 'pomoLong', f.longMin, 5, 60, 5),
        stepper(tr('Pomodoros until the long break', 'Pomodoros hasta el largo'), 'pomoLongEvery', f.longEvery, 2, 8, 1, ''),
        stepper(tr('Daily goal', 'Objetivo diario'), 'focusGoal', s.setting('focusGoal', 120), 15, 600, 15),
        toggle(tr('No pausing (strict mode)', 'Sin pausas (modo estricto)'), f.strict, (v) => s.setSetting('pomoStrict', v)),
        toggle(tr('Start the next one automatically', 'Empezar lo siguiente solo'), f.autoNext, (v) => s.setSetting('pomoAuto', v)),
        toggle(tr('Keep screen on', 'Pantalla siempre encendida'), f.keepAwake, (v) => s.setSetting('pomoAwake', v)),
      ]),
    );
  }
}

class _FocusSettingsPage extends StatelessWidget {
  const _FocusSettingsPage({required this.onEdit});
  final Future<void> Function(BuildContext, FocusSession?) onEdit;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final f = context.watch<FocusController>();
    final pad = MediaQuery.paddingOf(context);
    final today = dateOnly(DateTime.now());
    final list = s.sessions.values.where((x) => !x.start.isBefore(addDays(today, -6))).toList()..sort((a, b) => b.start.compareTo(a.start));
    final week = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    final perDay = [for (final d in week) s.focusMinutesOn(d)];
    final peak = perDay.fold<int>(1, max);
    final weekTotal = perDay.fold<int>(0, (a, b) => a + b);
    final goal = s.setting('focusGoal', 120);

    Widget step(IconData icon, Color color, String label, String key, int value, int minV, int maxV, int by, [String unit = 'min']) {
      Widget btn(IconData i, bool on, int to) => MPress(
            onTap: on ? () => s.setSetting(key, to) : null,
            haptic: true,
            radius: 17,
            scale: .88,
            child: SizedBox(width: 34, height: 34, child: Icon(i, size: 16, color: on ? C.text2 : C.ghost)),
          );
      return SizedBox(
        height: 58,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 0, 10, 0),
          child: Row(children: [
            SizedBox(width: 26, child: Icon(icon, size: 21, color: color)),
            const SizedBox(width: 14),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text))),
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(19)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                btn(Ic.minus, value > minV && !f.running, value - by),
                SizedBox(
                  width: 64,
                  child: Text(unit.isEmpty ? '$value' : '$value $unit', maxLines: 1, softWrap: false, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                ),
                btn(Ic.plus, value < maxV && !f.running, value + by),
              ]),
            ),
          ]),
        ),
      );
    }

    Widget sw(IconData icon, Color color, String label, String sub, bool v, ValueChanged<bool> on) => MPress(
          onTap: () => on(!v),
          scale: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.lg, 10, Sp.md, 10),
              child: Row(children: [
                SizedBox(width: 26, child: Icon(icon, size: 21, color: color)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(label, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
                    const SizedBox(height: 2),
                    Text(sub, style: TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.3)),
                  ]),
                ),
                const SizedBox(width: Sp.sm),
                Toggle(v, on),
              ]),
            ),
          ),
        );

    return Scaffold(
      backgroundColor: M.bg,
      body: Padding(
        padding: EdgeInsets.only(top: pad.top),
        child: EdgeFade(
          child: ListView(
            padding: EdgeInsets.fromLTRB(M.side, M.top, M.side, pad.bottom + Sp.x2),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                MRound(Ic.chevronLeft, tip: tr('Back', 'Atrás'), onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: Sp.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const SizedBox(height: M.titleNudge), 
                    Text('Pomodoro', maxLines: 1, style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1, color: C.text)),
                    SizedBox(height: 2),
                    Text(tr('Durations and log', 'Tiempos y registro'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                  ]),
                ),
              ]),
              const SizedBox(height: Sp.lg),
              Container(
                padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.md),
                decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('${weekTotal ~/ 60}h ${(weekTotal % 60).toString().padLeft(2, '0')}m',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.8, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                    const SizedBox(width: 8),
                    Padding(padding: EdgeInsets.only(bottom: 5), child: Text(tr('in 7 days', 'en 7 días'), style: TextStyle(fontSize: Fs.sm, color: C.faint))),
                  ]),
                  const SizedBox(height: Sp.lg),
                  SizedBox(
                    height: 96,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            TweenAnimationBuilder<double>(
                              tween: Tween(end: perDay[i] / peak),
                              duration: const Duration(milliseconds: 500),
                              curve: Mo.settle,
                              builder: (_, v, _) => Container(
                                height: 62 * v + 6,
                                margin: const EdgeInsets.symmetric(horizontal: 9),
                                decoration: BoxDecoration(color: week[i] == today ? C.text : C.picked, borderRadius: BorderRadius.circular(6)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(weekdayShort[week[i].weekday - 1].substring(0, 1).toUpperCase(),
                                style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: week[i] == today ? C.text : C.faint)),
                          ]),
                        ),
                    ]),
                  ),
                ]),
              ),
              MLabel(tr('Durations', 'Tiempos')),
              if (f.running)
                Padding(
                  padding: EdgeInsets.fromLTRB(4, 0, 4, Sp.sm),
                  child: Text(tr('Pause the timer to change them.', 'Pausa el temporizador para cambiarlos.'), style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                ),
              MGroup(children: [
                step(Ic.timer, C.text2, tr('Focus', 'Concentración'), 'pomoWork', f.workMin, 5, 180, 5),
                step(Ic.coffee, C.text2, tr('Short break', 'Descanso corto'), 'pomoShort', f.shortMin, 1, 30, 1),
                step(Ic.moon, C.text2, tr('Long break', 'Descanso largo'), 'pomoLong', f.longMin, 5, 60, 5),
                step(Ic.repeat, C.text2, tr('Long every', 'Largo cada'), 'pomoLongEvery', f.longEvery, 2, 8, 1, ''),
                step(Ic.target, C.text2, tr('Daily goal', 'Objetivo diario'), 'focusGoal', goal, 15, 600, 15),
              ]),
              MLabel(tr('Behavior', 'Comportamiento')),
              MGroup(children: [
                sw(Ic.lock, C.text2, tr('Strict mode', 'Modo estricto'), tr('No pausing while you focus', 'Sin pausar mientras te concentras'), f.strict, (v) => s.setSetting('pomoStrict', v)),
                sw(Ic.skipForward, C.text2, tr('Auto-continue', 'Seguir solo'), tr('Starts the next one without touching anything', 'Empieza lo siguiente sin tocar nada'), f.autoNext, (v) => s.setSetting('pomoAuto', v)),
                sw(Ic.sun, C.text2, tr('Screen on', 'Pantalla encendida'), tr('Doesn\'t turn off while running', 'No se apaga mientras corre'), f.keepAwake, (v) => s.setSetting('pomoAwake', v)),
              ]),
              MLabel(tr('Log', 'Registro'), count: list.length, trailing: MPress(
                onTap: () => onEdit(context, null),
                haptic: true,
                radius: 15,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(15)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Ic.plus, size: 14, color: C.text2),
                    SizedBox(width: 6),
                    Text(tr('Add', 'Añadir'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
                  ]),
                ),
              )),
              if (list.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: Sp.xl, horizontal: Sp.lg),
                  decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(M.radius)),
                  child: Column(children: [
                    Icon(Ic.hourglass, size: 22, color: C.faint),
                    SizedBox(height: Sp.sm),
                    Text(tr('No sessions yet', 'Aún sin sesiones'), style: TextStyle(color: C.text2, fontSize: Fs.base, fontWeight: FontWeight.w600)),
                    SizedBox(height: 2),
                    Text(tr('Start a Pomodoro and it\'ll show up here.', 'Empieza un Pomodoro y aparecerá aquí.'), textAlign: TextAlign.center, style: TextStyle(color: C.faint, fontSize: Fs.sm)),
                  ]),
                )
              else
                MGroup(children: [
                  for (final x in list)
                    MPress(
                      onTap: () => onEdit(context, x),
                      onLongPress: () {
                        s.deleteSession(x);
                        toast(context, tr('Session deleted', 'Sesión borrada'), many: (n) => n == 1 ? tr('Session deleted', 'Sesión borrada') : tr('$n sessions deleted', '$n sesiones borradas'), undo: true);
                      },
                      scale: 1,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(Sp.lg, 12, Sp.lg, 12),
                        child: Row(children: [
                          SizedBox(width: 26, child: _SessionIcon(x, size: 20)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(sessionTitle(x) ?? tr('Free session', 'Sesión libre'),
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: C.text)),
                              const SizedBox(height: 2),
                              Text('${DateFormat('EEE d, $hourFmt', Lang.code).format(x.start)}${x.note.isEmpty ? '' : ' · ${x.note}'}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                            ]),
                          ),
                          Text('${x.minutes} min', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.muted, fontFeatures: [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}
