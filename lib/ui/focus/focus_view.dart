import 'dart:async';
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
import 'dot_matrix.dart';
import '../../app/icons.dart';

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
  String? habitId;

  String? subjectId;

  String? lastSession;
  DateTime? _startedAt;
  DateTime? _runSince;
  int _base = 0;
  Timer? _timer;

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
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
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
        habitId ?? '',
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
    habitId = p[8].isEmpty ? null : p[8];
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
      _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    }
    notifyListeners();
  }

  void setHabit(String? id) {
    habitId = id;
    _persist();
    notifyListeners();
  }

  void noteLast(String note) {
    final s = lastSession == null ? null : _s.sessions[lastSession];
    if (s != null) _s.updateSession(s, note: note);
  }

  void stop() {
    if (stopwatch && elapsed >= 60) _record(elapsed ~/ 60);
    if (!stopwatch && phase == FocusPhase.work && elapsed >= 60) _record(elapsed ~/ 60);
    reset();
  }

  void skip() {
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

  void setTask(String? id) {
    taskId = id;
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
    final s = FocusSession(id: newId(), start: _startedAt ?? DateTime.now(), minutes: minutes, taskId: taskId, habitId: habitId);
    _s.addSession(s);
    lastSession = s.id;
    final sub = subjectId == null ? null : Vault.instance.subjects[subjectId];
    if (sub != null) {
      final k = dayKey(DateTime.now());
      sub.log[k] = (sub.log[k] ?? 0) + minutes;
      Vault.instance.saveSubject(sub);
    }
  }

  void _advance(bool finished) {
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
            switchOutCurve: Curves.easeInCubic,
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

class DotProgress extends StatefulWidget {
  const DotProgress({super.key, required this.value, required this.color, required this.count, required this.running});
  final double value;
  final Color color;
  final int count;
  final bool running;

  @override
  State<DotProgress> createState() => _DotProgressState();
}

class _DotProgressState extends State<DotProgress> with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.running && !AppState.instance.reduceMotion) _blink.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(DotProgress old) {
    super.didUpdateWidget(old);
    if (widget.running && !AppState.instance.reduceMotion && !_blink.isAnimating) _blink.repeat(reverse: true);
    if (!widget.running && _blink.isAnimating) _blink.stop();
  }

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filled = (widget.value.clamp(0.0, 1.0) * widget.count).floor();
    return AnimatedBuilder(
      animation: _blink,
      builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < widget.count; i++)
          AnimatedContainer(
            duration: Mo.base,
            curve: Mo.ease,
            width: 7,
            height: i < filled ? 7 : (i == filled && widget.running ? 7 : 5),
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              color: i < filled
                  ? widget.color
                  : i == filled && widget.running
                      ? widget.color.withValues(alpha: .25 + .6 * _blink.value)
                      : C.ghost.withValues(alpha: .6),
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
      ]),
    );
  }
}

Color phaseColor(FocusController f, Tq tq) => switch (f.phase) {
      FocusPhase.work => tq.accent,
      FocusPhase.shortBreak => C.green,
      FocusPhase.longBreak => C.teal,
    };

String phaseLabel(FocusController f) => f.stopwatch
    ? 'Cronómetro'
    : switch (f.phase) {
        FocusPhase.work => 'Concentración · ${f.cycle % f.longEvery + 1} de ${f.longEvery}',
        FocusPhase.shortBreak => 'Descanso',
        FocusPhase.longBreak => 'Descanso largo',
      };

class FocusView extends StatelessWidget {
  const FocusView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final color = phaseColor(f, tq);
    final today = dateOnly(DateTime.now());
    final todaySessions = s.sessions.values.where((x) => dateOnly(x.start) == today).toList();
    final todayMin = todaySessions.fold<int>(0, (a, b) => a + b.minutes);
    final goal = s.setting('focusGoal', 120);
    final task = f.taskId == null ? null : s.tasks[f.taskId];
    final habit = f.habitId == null ? null : s.habits[f.habitId];
    final last = f.lastSession == null ? null : s.sessions[f.lastSession];
    final askNote = last != null && last.note.isEmpty && DateTime.now().difference(last.start.add(Duration(minutes: last.minutes))).inMinutes < 15;
    final started = f.elapsed > 0 || f.running;
    final cycles = f.longEvery;

    return LayoutBuilder(builder: (context, c) {
      final dots = ((c.maxWidth - 60) / 12).floor().clamp(12, 56);
      final bar = Row(children: [
        if (onMenu != null) ...[IconBtn(Ic.menu, onTap: onMenu), const SizedBox(width: Sp.sm)],
        Opacity(
          opacity: f.running ? .5 : 1,
          child: SizedBox(
            width: 220,
            child: SegTabs<bool>(
              dense: true,
              items: const [(false, 'Pomodoro', null), (true, 'Cronómetro', null)],
              value: f.stopwatch,
              onChanged: (v) {
                if (!f.running) f.setMode(v);
              },
            ),
          ),
        ),
        const Spacer(),
        IconBtn(Ic.slidersHorizontal, tip: 'Ajustes y registro', onTap: () => _settingsSheet(context)),
        const SizedBox(width: Sp.xs),
        IconBtn(Ic.maximize2, tip: 'Modo Zen', onTap: () => openZen(context)),
      ]);
      return Stack(children: [
        Positioned(
          top: Sp.lg,
          left: Sp.lg + 2,
          right: Sp.lg,
          child: DragArea(child: bar),
        ),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Sp.xl, 72, Sp.xl, Sp.x3),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < cycles; i++)
                  AnimatedContainer(
                    duration: Mo.slow,
                    curve: Mo.ease,
                    width: i == f.cycle % cycles && !f.stopwatch ? 22 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: i < f.cycle % cycles ? color : (i == f.cycle % cycles ? color.withValues(alpha: .7) : C.ghost),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
              const SizedBox(height: Sp.md),
              AnimatedSwitcher(
                duration: springMs,
                child: Text(phaseLabel(f),
                    key: ValueKey(phaseLabel(f)),
                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, letterSpacing: .2, color: tq.muted)),
              ),
              const SizedBox(height: Sp.xl),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: min(c.maxWidth - 48, 620)),
                child: DotMatrixText(
                  text: _clock(f.stopwatch ? f.elapsed : f.remaining),
                  on: tq.text,
                  off: C.text.withValues(alpha: .06),
                  glow: f.running ? color : null,
                ),
              ),
              const SizedBox(height: Sp.xl),
              DotProgress(value: f.progress, color: color, count: dots, running: f.running),
              const SizedBox(height: Sp.x2),
              Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                _RoundGlass(icon: Ic.rotateCcw, tip: 'Terminar', visible: started && !(f.strict && f.running), onTap: f.stop),
                const SizedBox(width: Sp.xl),
                _PlayButton(f: f, color: color),
                const SizedBox(width: Sp.xl),
                _RoundGlass(icon: Ic.skipForward, tip: 'Saltar', visible: !f.stopwatch && !(f.strict && f.running), onTap: f.skip),
              ]),
              const SizedBox(height: Sp.x2),
              Pressable(
                onTap: () => _pickTask(context),
                child: AnimatedContainer(
                  duration: Mo.base,
                  curve: Mo.ease,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: Sp.sm + 1),
                  decoration: BoxDecoration(
                    color: task != null ? C.s7 : C.s4,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: task != null ? C.lineStrong : C.line),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(task != null ? Ic.target : Ic.plus, size: 15, color: task != null ? C.text : C.faint),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: Text(task?.title ?? 'Vincular tarea',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: task != null ? C.text : C.muted)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
              Pressable(
                onTap: () => _pickHabit(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Ic.flame, size: 14, color: habit != null ? habit.colorValue : C.faint),
                    const SizedBox(width: 6),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(habit?.name ?? 'Contar para un hábito',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: habit != null ? C.text2 : C.faint)),
                    ),
                  ]),
                ),
              ),
              if (askNote) ...[
                const SizedBox(height: 10),
                Btn('Sesión de ${last.minutes} min guardada · Añadir nota', icon: Ic.pencilLine, ghost: true, dense: true, onTap: () => _noteLast(context)),
              ],
              const SizedBox(height: Sp.xl),
              Hover(
                onTap: () => _settingsSheet(context),
                r: R.md,
                padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                builder: (_) => 
FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _Stat(value: '${todayMin ~/ 60}h ${(todayMin % 60).toString().padLeft(2, '0')}m', label: 'hoy'),
                  _Stat(value: '${todaySessions.length}', label: 'sesiones'),
                  _Stat(value: '${(todayMin / max(1, goal) * 100).round()} %', label: 'objetivo'),
                ])),
              ),
            ]),
          ),
        ),
      ]);
    });
  }

  Future<void> _settingsSheet(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final s = ctx.watch<AppState>();
        final today = dateOnly(DateTime.now());
        final list = s.sessions.values.where((x) => !x.start.isBefore(today.subtract(const Duration(days: 6)))).toList()..sort((a, b) => b.start.compareTo(a.start));
        final week = [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
        final perDay = [for (final d in week) s.focusMinutesOn(d)];
        final peak = perDay.fold<int>(1, max);
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .8,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            _Settings(f: FocusController.instance),
            const SectionHeader(title: 'Últimos 7 días'),
            SizedBox(
              height: 90,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text('${perDay[i]}', style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                      const SizedBox(height: 2),
                      Container(
                        height: 50 * perDay[i] / peak + 2,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(color: week[i] == today ? C.amber : C.s7, borderRadius: BorderRadius.circular(R.xs - 2)),
                      ),
                      const SizedBox(height: 4),
                      Text(weekdayShort[week[i].weekday - 1], style: TextStyle(fontSize: Fs.xs, color: week[i] == today ? C.text : C.faint)),
                    ]),
                  ),
              ]),
            ),
            SectionHeader(
              title: 'Registro',
              trailing: Btn('Añadir sesión', icon: Ic.plus, ghost: true, dense: true, onTap: () => _editSession(ctx, null)),
            ),
            for (final x in list)
              Hover(
                onTap: () => _editSession(ctx, x),
                padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                builder: (h) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.sm),
                  child: Row(children: [
                    const Icon(Ic.hourglass, size: 16, color: C.faint),
                    const SizedBox(width: Sp.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.taskId != null ? (s.tasks[x.taskId]?.title ?? 'Tarea borrada') : (x.habitId != null ? (s.habits[x.habitId]?.name ?? 'Hábito') : 'Sin tarea'),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text)),
                        const SizedBox(height: 2),
                        Text('${DateFormat('EEE d, HH:mm', 'es').format(x.start)} · ${x.minutes} min${x.note.isEmpty ? '' : ' · ${x.note}'}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                      ]),
                    ),
                    Opacity(opacity: h ? 1 : 0, child: IconBtn(Ic.x, size: 28, iconSize: 14, tip: 'Borrar sesión', onTap: () => s.deleteSession(x))),
                  ]),
                ),
              ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: Sp.lg),
                child: Text('Aún sin sesiones. Empieza un Pomodoro y aparecerá aquí.', style: TextStyle(color: C.muted, fontSize: Fs.sm)),
              ),
          ]),
        );
      },
    );
  }

  Future<void> _pickHabit(BuildContext context) async {
    final s = AppState.instance;
    final r = await _pickFrom(context, 'Al acabar, suma a…', [
      ('', 'Ningún hábito', null),
      for (final h in s.activeHabits) (h.id, h.name, h.colorValue),
    ]);
    if (r != null) FocusController.instance.setHabit(r.isEmpty ? null : r);
  }

  static Future<String?> _pickFrom(BuildContext context, String title, List<(String, String, Color?)> items) {
    return showSqDialog<String>(
      context,
      width: 420,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.xl, Sp.md, Sp.md),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.md, 0, Sp.md, Sp.md),
            child: Text(title, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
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
                              ? const Icon(Ic.ban, size: 15, color: C.faint)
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
    final r = await askText(context, '¿Qué has hecho?', hint: 'Una línea sobre esta sesión', ok: 'Guardar nota');
    if (r != null) FocusController.instance.noteLast(r);
  }

  Future<void> _editSession(BuildContext context, FocusSession? x) async {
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
            Text(x == null ? 'Añadir sesión' : 'Editar sesión', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            const SizedBox(height: Sp.lg),
            Align(
              alignment: Alignment.centerLeft,
              child: Btn(DateFormat("EEE d MMM, HH:mm", 'es').format(start), icon: Ic.calendar, onTap: () async {
                final d = await showDatePicker(context: ctx, firstDate: DateTime(2000), lastDate: DateTime.now(), initialDate: start);
                if (d == null || !ctx.mounted) return;
                final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(start));
                set(() => start = DateTime(d.year, d.month, d.day, t?.hour ?? start.hour, t?.minute ?? start.minute));
              }),
            ),
            const SizedBox(height: Sp.sm),
            Field(controller: minutes, hint: 'Minutos', icon: Ic.timer),
            const SizedBox(height: Sp.sm),
            Field(controller: note, hint: 'Nota (opcional)', icon: Ic.pencilLine),
            const SizedBox(height: Sp.xl),
            dialogActions(ctx, ok: 'Guardar sesión', onOk: () => Navigator.pop(ctx, true), onCancel: () => Navigator.pop(ctx, false)),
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

  Future<void> _pickTask(BuildContext context) async {
    final s = AppState.instance;
    final tasks = s.tasksFor(const Sel.smart(SmartList.all)).where((t) => t.isOpen).toList();
    final r = await _pickFrom(context, 'Vincular tarea', [
      ('', 'Sin tarea', null),
      for (final t in tasks) (t.id, t.title, s.colorOf(t)),
    ]);
    if (r != null) FocusController.instance.setTask(r.isEmpty ? null : r);
  }
}
