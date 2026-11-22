import 'dart:math';

import '../../mobile/m_kit.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import 'today_view.dart';
import '../../app/icons.dart';

class UpcomingView extends StatefulWidget {
  const UpcomingView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<UpcomingView> createState() => _UpcomingViewState();
}

class _UpcomingViewState extends State<UpcomingView> {
  DateTime _start = dateOnly(DateTime.now());

  DateTime _today = dateOnly(DateTime.now());

  Map<DateTime, List<Task>> _byDay(AppState s, List<DateTime> days) {
    final first = days.first, last = days.last;
    final by = <DateTime, List<Task>>{};
    for (final t in s.tasks.values) {
      if (t.deletedAt != null || t.isNote || t.due == null || !(t.isOpen || s.showCompleted)) continue;
      final d = dateOnly(t.due!);
      if (d.isBefore(first) || d.isAfter(last)) continue;
      by.putIfAbsent(d, () => []).add(t);
    }
    final cmp = s.compareFor(SortBy.smart);
    for (final r in by.values) {
      r.sort((a, b) {
        if (a.isOpen != b.isOpen) return a.isOpen ? -1 : 1;
        return cmp(a, b);
      });
    }
    return by;
  }

  void _drop(AppState s, String id, DateTime d) {
    final t = s.tasks[id];
    if (t == null) return;
    haptic(true);
    s.update(t, (t) {
      final o = t.due;
      t.due = o != null && t.hasTime ? DateTime(d.year, d.month, d.day, o.hour, o.minute) : d;
    }, label: 'Cambiar fecha');
  }

  String _dayName(DateTime d, DateTime today) {
    if (d == today) return 'Hoy';
    if (d == addDays(today, 1)) return 'Mañana';
    return toBeginningOfSentenceCase(DateFormat('EEEE', 'es').format(d));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final nav = Nav.instance;
    final columns = s.setting('upcomingColumns', true) && nav.wide;
    final today = dateOnly(DateTime.now());
    if (today != _today) {
      if (_start == _today) _start = today;
      _today = today;
    }
    final days = [for (var i = 0; i < 30; i++) addDays(_start, i)];
    final end = days.last;
    final by = _byDay(s, days);
    List<Task> on(DateTime d) => by[d] ?? const [];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHeader(
        title: 'Próximos',
        subtitle: columns
            ? '${DateFormat('d MMM', 'es').format(_start)} – ${DateFormat('d MMM', 'es').format(end)}'
            : 'Los próximos 30 días',
        onMenu: widget.onMenu,
        actions: [
          if (nav.wide) ...[
            SoftButton(icon: Ic.columns3, tooltip: 'Columnas', on: columns, onTap: () => s.setSetting('upcomingColumns', true)),
            SoftButton(icon: Ic.list, tooltip: 'Lista', on: !columns, onTap: () => s.setSetting('upcomingColumns', false)),
          ],
          if (_start != today) SoftButton(label: 'Hoy', onTap: () => setState(() => _start = today)),
          SoftButton(icon: Ic.chevronLeft, tooltip: 'Semana anterior', onTap: () => setState(() => _start = addDays(_start, -7))),
          SoftButton(icon: Ic.chevronRight, tooltip: 'Semana siguiente', onTap: () => setState(() => _start = addDays(_start, 7))),
        ],
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: columns
              ? ListView.builder(
                  key: const ValueKey('cols'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
                  itemCount: days.length,
                  itemBuilder: (_, i) {
                    final d = days[i];
                    final items = on(d);
                    final total = items.length;
                    final doneN = items.where((t) => !t.isOpen).length;
                    return DragTarget<String>(
                      onAcceptWithDetails: (det) => _drop(s, det.data, d),
                      builder: (ctx, cand, _) => AnimatedContainer(
                        duration: Mo.fast,
                        curve: Mo.ease,
                        width: 262,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: cand.isNotEmpty ? C.active : Colors.transparent,
                          border: Border(right: BorderSide(color: tq.line)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 4, 2, 10),
                            child: Row(children: [
                              Expanded(
                                child: Text(_dayName(d, today),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, letterSpacing: -.3, color: C.text)),
                              ),
                              const SizedBox(width: Sp.sm),
                              Text(DateFormat('d MMM', 'es').format(d),
                                  style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontFeatures: [FontFeature.tabularFigures()])),
                              const SizedBox(width: 8),
                              _MiniRing(v: total == 0 ? 0 : doneN / total),
                            ]),
                          ),
                          Expanded(
                            child: ListView(children: [
                              for (final t in items) TaskTile(key: ValueKey(t.id), task: t, card: true, showDate: false, draggable: true),
                              QuickAdd(sel: const Sel.smart(SmartList.inbox), day: d, compact: true, hint: 'Añadir'),
                            ]),
                          ),
                        ]),
                      ),
                    );
                  },
                )
              : ListView(
                  key: const ValueKey('list'),
                  padding: EdgeInsets.fromLTRB(nav.wide ? 30 : M.side, nav.wide ? 4 : 0, nav.wide ? 30 : M.side, 120),
                  children: [
                    for (final d in days)
                      if (on(d).isNotEmpty || d == today)
                        DragTarget<String>(
                          onAcceptWithDetails: (det) => _drop(s, det.data, d),
                          builder: (ctx, cand, _) {
                            final items = on(d);
                            final label = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_dayName(d, today),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, letterSpacing: -.3, color: C.text)),
                              const SizedBox(height: 2),
                              Text(DateFormat('d MMM', 'es').format(d),
                                  maxLines: 1, style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontFeatures: [FontFeature.tabularFigures()])),
                            ]);
                            if (!nav.wide) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: Sp.sm),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  MLabel(_dayName(d, today), count: items.isEmpty ? null : items.length, trailing: Text(DateFormat('d MMM', 'es').format(d), style: const TextStyle(fontSize: 13, color: C.faint))),
                                  AnimatedContainer(
                                    duration: MMo.base,
                                    decoration: BoxDecoration(color: cand.isNotEmpty ? M.card2 : M.card, borderRadius: BorderRadius.circular(M.radius)),
                                    clipBehavior: Clip.antiAlias,
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    child: items.isEmpty
                                        ? const Padding(padding: EdgeInsets.fromLTRB(Sp.lg, 10, Sp.lg, 10), child: Text('Nada por ahora. Toca + para apuntar algo.', style: TextStyle(fontSize: 14, color: C.faint)))
                                        : Column(children: [for (final t in items) TaskTile(key: ValueKey(t.id), task: t, showDate: false)]),
                                  ),
                                ]),
                              );
                            }
                            final list = Column(children: [
                              for (final t in items) TaskTile(key: ValueKey(t.id), task: t, card: true, showDate: false, draggable: true),
                              if (items.isEmpty) QuickAdd(sel: const Sel.smart(SmartList.inbox), day: d, compact: true, hint: 'Nada hoy. Añadir…'),
                            ]);
                            return AnimatedContainer(
                              duration: Mo.fast,
                              curve: Mo.ease,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: cand.isNotEmpty ? C.active : Colors.transparent,
                                border: Border(bottom: BorderSide(color: tq.line)),
                              ),
                              child: nav.wide
                                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      SizedBox(width: 140, child: label),
                                      Expanded(child: list),
                                    ])
                                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, const SizedBox(height: 8), list]),
                            );
                          },
                        ),
                  ],
                ),
        ),
      ),
    ]);
  }
}

class _MiniRing extends StatelessWidget {
  const _MiniRing({required this.v});
  final double v;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: v),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (_, x, _) => CustomPaint(size: const Size(16, 16), painter: _RingP(x, C.muted, C.s7)),
    );
  }
}

class _RingP extends CustomPainter {
  _RingP(this.v, this.c, this.track);
  final double v;
  final Color c;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r.deflate(1.2), 0, pi * 2, false, p..color = track);
    canvas.drawArc(r.deflate(1.2), -pi / 2, pi * 2 * max(.06, v), false, p..color = c);
  }

  @override
  bool shouldRepaint(_RingP o) => o.v != v || o.c != c;
}
