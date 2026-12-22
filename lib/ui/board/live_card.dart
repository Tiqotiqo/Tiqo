import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/sidebar.dart' show smartIcons;
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/nlp.dart';
import '../common.dart';
import '../database/db_view.dart' show DbBody, DbIcon, openDbPage;
import '../dots.dart';
import '../glyph.dart';
import '../kit.dart';
import '../motion/motion.dart' show NumberFlow, StrikeText;
import '../study/study_view.dart' show StudyNav, topicStates;
import '../tasks/task_detail.dart' show openTask;
import '../tasks/task_fx.dart' show finishTask;
import 'live_data.dart';

IconData liveIcon(LiveRef r) => switch (r.kind) {
      LiveKind.tasks => r.sel?.smart != null
          ? smartIcons[r.sel!.smart]!
          : r.sel?.tag != null
              ? Ic.hash
              : Ic.list,
      LiveKind.week => Ic.calendarRange,
      LiveKind.db => Ic.database,
      LiveKind.count => r.ref.startsWith('countdown:') ? Ic.hourglass : Ic.exam,
      LiveKind.stat => Ic.chartColumn,
      LiveKind.topics => Ic.student,
    };

/// Ir a donde vive lo que enseña la tarjeta.
void openLive(BuildContext context, LiveRef r) {
  final nav = Nav.instance;
  void study(String? id) {
    StudyNav.open = id;
    nav.go(Dest.study);
  }

  switch (r.kind) {
    case LiveKind.tasks:
      if (r.sel != null) nav.select(r.sel!);
    case LiveKind.week:
      nav.go(Dest.upcoming);
    case LiveKind.db:
      if (Vault.instance.dbs.containsKey(r.ref)) openDbPage(r.ref);
    case LiveKind.count:
      final c = countOf(r);
      c?.countdown != null || r.ref.startsWith('countdown:') ? nav.go(Dest.countdowns) : study(c?.subject);
    case LiveKind.stat:
      final s = statOf(r).subject;
      s != null ? study(s) : nav.go(r.ref == 'focus' ? Dest.focus : Dest.stats);
    case LiveKind.topics:
      study(r.ref);
  }
}

class LiveCard extends StatelessWidget {
  const LiveCard({super.key, required this.live, this.active = false, this.onChanged});
  final LiveRef live;

  /// Elegida en el tablero: solo entonces su contenido se desliza, para no robarle el gesto al tablero.
  final bool active;
  final ValueChanged<LiveRef>? onChanged;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppState.instance, Vault.instance]),
        builder: (context, _) => ScrollConfiguration(
          behavior: _Still(active),
          child: switch (live.kind) {
            LiveKind.tasks => _Tasks(live: live),
            LiveKind.week => _Week(live: live),
            LiveKind.db => _Db(live: live, onChanged: onChanged),
            LiveKind.count => _Count(live: live),
            LiveKind.stat => _Stat(live: live),
            LiveKind.topics => _Topics(live: live),
          },
        ),
      );
}

class _Still extends MaterialScrollBehavior {
  const _Still(this.on);
  final bool on;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => on ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics();
  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
  @override
  bool shouldNotify(_Still old) => old.on != on;
}

class _Head extends StatelessWidget {
  const _Head({required this.live, this.lead, this.title, this.trailing});
  final LiveRef live;
  final Widget? lead;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.sm, Sp.sm, 0),
        child: SizedBox(
          height: 36,
          child: Row(children: [
            lead ?? Icon(liveIcon(live), size: 16, color: C.muted),
            const SizedBox(width: Sp.sm),
            Expanded(
              child: Text(title ?? live.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.1)),
            ),
            if (trailing != null) ...[const SizedBox(width: Sp.sm), trailing!],
            IconBtn(Ic.maximize2, size: 28, iconSize: 14, tip: tr('Open', 'Abrir'), onTap: () => openLive(context, live)),
          ]),
        ),
      );
}

class _Gone extends StatelessWidget {
  const _Gone(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.lg),
          child: Text(text, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
        ),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.t, {super.key, this.day = true});
  final Task t;
  final bool day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final done = !t.isOpen;
    final when = t.due == null || done || (!day && !t.hasTime) ? '' : (day ? fmtDue(t, now) : fmtTime(t.due!));
    return Hover(
      onTap: () => openTask(context, t),
      r: R.sm,
      builder: (_) => Row(children: [
        CheckBurst(
          checked: done,
          color: t.priority == Priority.none ? C.dim : priorityColor(t.priority, C.dim),
          half: AppState.instance.inProgress(t),
          size: 16,
          square: false,
          onTap: () => done ? AppState.instance.toggle(t) : finishTask(context, t),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, height: 1.35, color: done ? C.faint : C.text),
              child: StrikeText(t.title, struck: done, maxLines: 1, color: C.faint),
            ),
          ),
        ),
        if (when.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: Sp.sm, right: Sp.sm),
            child: Text(when, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: t.isOverdue(now) ? C.late : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
      ]),
    );
  }
}

class _AddLine extends StatefulWidget {
  const _AddLine({super.key, this.sel, this.day});
  final Sel? sel;
  final DateTime? day;

  @override
  State<_AddLine> createState() => _AddLineState();
}

class _AddLineState extends State<_AddLine> {
  final _c = TextEditingController();
  late final _f = FocusNode(onKeyEvent: (_, e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _on = false);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  });
  bool _on = false;

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus && _on && mounted) setState(() => _on = false);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _send() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    final s = AppState.instance;
    final p = parseQuick(t, DateTime.now(), listNames: [for (final l in s.activeLists) l.name]);
    p.due ??= widget.day;
    s.addParsed(p, context: widget.sel);
    _c.clear();
    _f.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) {
      return Hover(
        onTap: () {
          setState(() => _on = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _f.requestFocus();
          });
        },
        r: R.sm,
        builder: (h) => SizedBox(
          height: 34,
          child: Row(children: [
            SizedBox(width: 34, child: Icon(Ic.plus, size: 15, color: h ? C.text : C.dim)),
            Expanded(child: Text(tr('Add a task', 'Añadir tarea'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim))),
          ]),
        ),
      );
    }
    return Container(
      height: 34,
      decoration: BoxDecoration(color: C.hover, borderRadius: BorderRadius.circular(R.sm)),
      child: Row(children: [
        const SizedBox(width: 34, child: Icon(Ic.plus, size: 15, color: C.text)),
        Expanded(
          child: TextField(
            controller: _c,
            focusNode: _f,
            onSubmitted: (_) => _send(),
            style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text),
            cursorColor: C.text,
            decoration: InputDecoration(
              isCollapsed: true,
              filled: false,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              hintText: tr('tomorrow 5pm !high', 'mañana 17:00 !alta'),
              hintStyle: const TextStyle(fontSize: Fs.sm, color: C.dim),
            ),
          ),
        ),
        IconBtn(Ic.mArrowUpwardRounded, size: 28, iconSize: 15, tip: tr('Add', 'Añadir'), onTap: _send),
        const SizedBox(width: 3),
      ]),
    );
  }
}

class _Tasks extends StatelessWidget {
  const _Tasks({required this.live});
  final LiveRef live;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance, sel = live.sel;
    final list = s.lists[sel?.listId];
    final gone = sel == null || sel.listId != null && list == null || sel.filter != null && !s.filters.containsKey(sel.filter);
    final all = gone ? const <Task>[] : liveTasks(live);
    final done = all.where((t) => !t.isOpen).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(
        live: live,
        lead: list == null ? null : (list.emoji.isEmpty ? Container(width: 10, height: 10, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: list.colorValue, borderRadius: BorderRadius.circular(3))) : Glyph(list.emoji, size: 16, color: list.colorValue)),
        trailing: all.isEmpty
            ? null
            : all.length <= 10
                ? Semantics(label: tr('$done of ${all.length} done', '$done de ${all.length} hechas'), child: SizedBox(width: all.length * 9 - 4, height: 5, child: DotTrack.count(done, all.length)))
                : Text('${all.length - done}', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
      ),
      Expanded(
        child: gone
            ? _Gone(tr('This list was deleted', 'Esta lista se borró'))
            : all.isEmpty
                ? _Gone(tr('All clear here.', 'Aquí está todo hecho.'))
                : EdgeFade(
                    top: 20,
                    bottom: 36,
                    child: ListView.builder(
                      primary: false,
                      padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.xs, Sp.sm, Sp.sm),
                      itemCount: all.length,
                      itemBuilder: (_, i) => _Row(all[i], key: ValueKey(all[i].id)),
                    ),
                  ),
      ),
      if (!gone) Padding(padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), child: _AddLine(sel: sel)),
    ]);
  }
}

class _Week extends StatefulWidget {
  const _Week({required this.live});
  final LiveRef live;

  @override
  State<_Week> createState() => _WeekState();
}

class _WeekState extends State<_Week> {
  int _i = 0;

  @override
  Widget build(BuildContext context) {
    final week = liveWeek();
    final (day, tasks) = week[_i];
    final open = week.fold<int>(0, (a, d) => a + d.$2.where((t) => t.isOpen).length);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(
        live: widget.live,
        trailing: Text(open == 1 ? tr('1 task', '1 tarea') : tr('$open tasks', '$open tareas'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Sp.sm, Sp.xs, Sp.sm, Sp.xs),
        child: Row(children: [
          for (final (i, (d, list)) in week.indexed)
            Expanded(
              child: Hover(
                onTap: () => setState(() => _i = i),
                r: R.md,
                on: i == _i,
                onColor: C.active,
                scale: .95,
                builder: (h) => SizedBox(
                  height: 78,
                  child: Column(children: [
                    const SizedBox(height: Sp.sm),
                    Text(DateFormat('EEE', Lang.code).format(d).replaceAll('.', ''), maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: i == _i ? C.text2 : C.dim)),
                    Text('${d.day}', style: TextStyle(fontSize: Fs.lg, height: 1.3, fontWeight: FontWeight.w600, color: i == _i || h ? C.text : (list.isEmpty ? C.dim : C.text2), fontFeatures: const [FontFeature.tabularFigures()])),
                    const Spacer(),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (final t in list.take(5))
                        Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(shape: BoxShape.circle, color: t.isOpen ? (i == _i ? C.text : C.muted) : C.ghost)),
                      if (list.isEmpty) const SizedBox(height: 5),
                    ]),
                    const SizedBox(height: 10),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.base,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          child: tasks.isEmpty
              ? KeyedSubtree(key: ValueKey('e$_i'), child: _Gone(tr('Nothing on ${DateFormat('EEEE', 'en').format(day)}. Leave it like that.', 'Nada el ${DateFormat('EEEE', Lang.code).format(day)}. Déjalo así.')))
              : EdgeFade(
                  key: ValueKey(_i),
                  top: 16,
                  bottom: 32,
                  child: ListView(primary: false, padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), children: [for (final t in tasks) _Row(t, day: false, key: ValueKey(t.id))]),
                ),
        ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), child: _AddLine(key: ValueKey('add$_i'), day: day)),
    ]);
  }
}

class _Db extends StatelessWidget {
  const _Db({required this.live, this.onChanged});
  final LiveRef live;
  final ValueChanged<LiveRef>? onChanged;

  @override
  Widget build(BuildContext context) {
    final db = Vault.instance.dbs[live.ref];
    if (db == null) return Column(children: [_Head(live: live, title: tr('Database', 'Base de datos')), Expanded(child: _Gone(tr('This database was deleted', 'Esta base de datos se borró')))]);
    final view = db.view(live.view);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(
        live: live,
        lead: DbIcon(db: db, size: 22),
        trailing: db.views.length < 2
            ? null
            : KMenu<String>(
                items: () => [for (final v in db.views) MenuOpt(v.id, v.name, selected: v.id == view.id)],
                onSelected: (id) => onChanged?.call(live.withView(id)),
                tip: tr('Change view', 'Cambiar de vista'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: Text(view.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))),
                    const SizedBox(width: 3),
                    const Icon(Ic.chevronDown, size: 12, color: C.faint),
                  ]),
                ),
              ),
      ),
      Expanded(
        child: EdgeFade(
          top: 20,
          bottom: 36,
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.md),
            child: DbBody(db: db, view: view, embedded: true, limit: 60),
          ),
        ),
      ),
    ]);
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.live});
  final LiveRef live;

  @override
  Widget build(BuildContext context) {
    final c = countOf(live);
    if (c == null) {
      return Column(children: [
        _Head(live: live, title: live.ref.startsWith('countdown:') ? tr('Countdown', 'Cuenta atrás') : tr('Next exam', 'Próximo examen')),
        Expanded(child: _Gone(live.ref.startsWith('countdown:') ? tr('This countdown was deleted', 'Esta cuenta atrás se borró') : tr('No exam in sight. Enjoy it.', 'Ningún examen a la vista. Disfrútalo.'))),
      ]);
    }
    final d = c.days, n = d.abs();
    final date = DateFormat(Lang.es ? 'EEE d MMM' : 'EEE, MMM d', Lang.code).format(c.date).replaceAll('.', '');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(live: live, lead: Container(width: 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(shape: BoxShape.circle, color: Color(c.color)))),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.md),
          child: _Fit(
            top: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.bottomLeft, child: d == 0 ? Text(tr('Today', 'Hoy'), style: _big) : NumberFlow(n, style: _big))),
              const SizedBox(width: Sp.sm),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text('${[if (d != 0) d > 0 ? (n == 1 ? tr('day', 'día') : tr('days', 'días')) : tr('days ago', 'días desde'), if (c.sub.isNotEmpty) c.sub].join(' · ')}\n$date',
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, height: 1.35, fontWeight: FontWeight.w500, color: C.faint)),
                ),
              ),
            ]),
            bottom: (h) => DotCount(d, color: d < 0 ? C.dim : C.text, rows: (h / 11).floor().clamp(1, 6), pitch: 11),
          ),
        ),
      ),
    ]);
  }
}

const _big = TextStyle(fontSize: 40, height: 1, fontWeight: FontWeight.w700, letterSpacing: -1.4, color: C.text, fontFeatures: [FontFeature.tabularFigures()]);

/// Cifra arriba y puntos abajo ocupando lo que quede de alto.
class _Fit extends StatelessWidget {
  const _Fit({required this.top, required this.bottom});
  final Widget top;
  final Widget Function(double height) bottom;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: Sp.xs),
        SizedBox(height: 44, child: top),
        const SizedBox(height: Sp.md),
        Expanded(child: LayoutBuilder(builder: (_, c) => c.maxHeight < 10 ? const SizedBox.shrink() : ClipRect(child: Align(alignment: Alignment.bottomCenter, child: bottom(c.maxHeight))))),
      ]);
}

class _Stat extends StatelessWidget {
  const _Stat({required this.live});
  final LiveRef live;

  @override
  Widget build(BuildContext context) {
    final s = statOf(live);
    final today = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(live: live),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.md),
          child: _Fit(
            top: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(s.value, maxLines: 1, style: _big),
              if (s.unit.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 3, bottom: 3), child: Text(s.unit, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text2))),
              const SizedBox(width: Sp.sm),
              Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(s.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)))),
            ]),
            bottom: (h) => s.goal != null
                ? DotTrack(s.goal!, dot: 7)
                : DotChart(series: [s.week], highlight: 6, height: h, colors: const [C.text], labels: h < 56 ? null : [for (final d in days) DateFormat('EEEEE', Lang.code).format(d).toUpperCase()]),
          ),
        ),
      ),
    ]);
  }
}

class _Topics extends StatelessWidget {
  const _Topics({required this.live});
  final LiveRef live;

  @override
  Widget build(BuildContext context) {
    final s = Vault.instance.subjects[live.ref];
    if (s == null) return Column(children: [_Head(live: live, title: tr('Topics', 'Temas')), Expanded(child: _Gone(tr('This subject was deleted', 'Esta asignatura se borró')))]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Head(
        live: live,
        lead: Container(width: 8, height: 8, margin: const EdgeInsets.symmetric(horizontal: 4), decoration: BoxDecoration(shape: BoxShape.circle, color: Color(s.color))),
        trailing: Text('${(s.progress * 100).round()} %', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.xs, Sp.lg, Sp.sm), child: SizedBox(height: 5, child: DotTrack(s.progress))),
      Expanded(
        child: s.topics.isEmpty
            ? _Gone(tr('Add the topics of the syllabus and they show up here.', 'Añade los temas del temario y salen aquí.'))
            : EdgeFade(
                top: 20,
                bottom: 36,
                child: ListView(primary: false, padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, Sp.sm), children: [
                  for (final t in s.topics)
                    Hover(
                      onTap: () {
                        haptic();
                        t.status = (t.status + 1) % 4;
                        t.last = DateTime.now();
                        Vault.instance.saveSubject(s);
                      },
                      r: R.sm,
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 7),
                      builder: (h) => Row(children: [
                        Expanded(child: Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.35, fontWeight: FontWeight.w500, color: t.status == 3 ? C.faint : C.text))),
                        const SizedBox(width: Sp.sm),
                        if (h) Padding(padding: const EdgeInsets.only(right: Sp.sm), child: Text(topicStates[t.status.clamp(0, 3)], maxLines: 1, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                        for (var i = 0; i < 3; i++)
                          AnimatedContainer(duration: Mo.base, width: 6, height: 6, margin: const EdgeInsets.only(left: 3), decoration: BoxDecoration(shape: BoxShape.circle, color: i < t.status ? (t.status == 3 ? Color(s.color) : C.text2) : C.active)),
                      ]),
                    ),
                ]),
              ),
      ),
    ]);
  }
}

/// Silueta de una tarjeta viva con sus datos de verdad, para las vistas previas.
void paintLive(Canvas canvas, Rect r, LiveRef live) {
  if (r.width < 16 || r.height < 12) return;
  canvas.save();
  canvas.clipRect(r);
  final k = (min(r.width, r.height * 1.5) / 110).clamp(.45, 1.6);
  final p = Paint();
  void dot(double x, double y, double d, Color c) => canvas.drawCircle(Offset(x, y), d / 2, p..color = c);
  void line(double x, double y, double w, Color c, [double h = 2]) => canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y - h * k / 2, max(0, w), h * k), Radius.circular(h)), p..color = c);
  final pad = 9 * k, left = r.left + pad, right = r.right - pad, w = right - left;
  line(left, r.top + pad, w * .38, C.muted, 2.4);
  final top = r.top + pad + 11 * k;
  switch (live.kind) {
    case LiveKind.tasks || LiveKind.topics:
      final topics = Vault.instance.subjects[live.ref]?.topics;
      final n = live.kind == LiveKind.tasks ? max(2, liveTasks(live).length) : max(2, topics?.length ?? 0);
      for (var i = 0; i < n; i++) {
        final y = top + i * 9 * k;
        if (y > r.bottom - 5 * k) break;
        final len = w * (.4 + .35 * ((i * 37) % 10) / 10);
        if (live.kind == LiveKind.tasks) {
          canvas.drawCircle(Offset(left + 2.2 * k, y), 2.2 * k, Paint()..style = PaintingStyle.stroke..strokeWidth = .9 * k..color = C.muted);
          line(left + 8 * k, y, len, C.ghost);
        } else {
          line(left, y, len * .8, C.ghost);
          for (var j = 0; j < 3; j++) {
            dot(right - (2 - j) * 5 * k, y, 3 * k, j < (topics != null && i < topics.length ? topics[i].status : 1) ? C.text2 : C.picked);
          }
        }
      }
    case LiveKind.week:
      final week = liveWeek();
      for (var i = 0; i < 7; i++) {
        final x = left + w * (i + .5) / 7;
        line(x - 3 * k, top + 2 * k, 6 * k, i == 0 ? C.text2 : C.ghost, 2.4);
        for (var j = 0; j < min(4, week[i].$2.length); j++) {
          dot(x, top + 10 * k + j * 6 * k, 3.4 * k, i == 0 ? C.text : C.dim);
        }
      }
    case LiveKind.db:
      final db = Vault.instance.dbs[live.ref];
      final cols = min(4, max(3, db?.props.length ?? 3));
      for (var y = top; y < r.bottom - 3 * k; y += 9 * k) {
        for (var c = 0; c < cols; c++) {
          line(left + w * c / cols, y, w / cols * (c == 0 ? .7 : .5), y == top ? C.dim : C.ghost);
        }
        canvas.drawRect(Rect.fromLTWH(left, y + 4 * k, w, .6), p..color = C.active);
      }
    case LiveKind.count || LiveKind.stat:
      final c = live.kind == LiveKind.count ? countOf(live) : null;
      final s = live.kind == LiveKind.stat ? statOf(live) : null;
      final tp = TextPainter(
        text: TextSpan(text: s?.value ?? (c == null ? '–' : '${c.days.abs()}'), style: TextStyle(fontFamily: appFont, fontSize: 17 * k, height: 1, fontWeight: FontWeight.w700, letterSpacing: -.5, color: C.text)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(left, top - 3 * k));
      tp.dispose();
      final y0 = top + 20 * k;
      if (s != null && s.week.isNotEmpty) {
        final peak = max(1, s.week.reduce(max));
        final rows = ((r.bottom - pad * .6 - y0) / (5 * k)).floor().clamp(1, 5);
        for (var i = 0; i < 7; i++) {
          final lit = (s.week[i] / peak * rows).ceil();
          for (var j = 0; j < rows; j++) {
            dot(left + w * (i + .5) / 7, r.bottom - pad * .6 - j * 5 * k, 3 * k, j < lit ? (i == 6 ? C.text : C.dim) : C.picked);
          }
        }
      } else {
        final cols = max(1, (w / (5 * k)).floor());
        final lit = c?.days.abs() ?? ((s?.goal ?? 0) * cols).round();
        for (var i = 0; i < (s != null ? cols : cols * 2); i++) {
          final y = y0 + (i ~/ cols) * 5 * k + 2 * k;
          if (y > r.bottom - 2) break;
          dot(left + (i % cols + .5) * 5 * k, y, 3 * k, i < lit ? C.text2 : C.picked);
        }
      }
  }
  canvas.restore();
}
