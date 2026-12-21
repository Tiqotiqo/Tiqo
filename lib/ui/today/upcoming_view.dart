
import '../../mobile/m_kit.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../dots.dart';
import '../kit.dart' show SegTabs, Hover, reduceMotion;
import '../tasks/quick_add.dart';
import '../tasks/task_tile.dart';
import 'today_view.dart';
import '../../app/icons.dart';
import '../../app/lang.dart';

class UpcomingView extends StatefulWidget {
  const UpcomingView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<UpcomingView> createState() => _UpcomingViewState();
}

class _UpcomingViewState extends State<UpcomingView> {
  DateTime _start = dateOnly(DateTime.now());

  DateTime _today = dateOnly(DateTime.now());
  final _opened = <DateTime>{};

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
        if (a.shownOpen != b.shownOpen) return a.shownOpen ? -1 : 1;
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
    }, label: tr('Change date', 'Cambiar fecha'));
  }

  String _dayName(DateTime d, DateTime today) {
    if (d == today) return tr('Today', 'Hoy');
    if (d == addDays(today, 1)) return tr('Tomorrow', 'Mañana');
    return toBeginningOfSentenceCase(DateFormat('EEEE', Lang.code).format(d));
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
        title: tr('Upcoming', 'Próximos'),
        subtitle: columns
            ? '${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(_start)} – ${DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(end)}'
            : tr('The next 30 days', 'Los próximos 30 días'),
        onMenu: widget.onMenu,
        actions: [
          if (nav.wide) ...[
            SizedBox(
              width: 190,
              child: SegTabs<bool>(
                items: [(true, tr('Days', 'Días'), Ic.columns3), (false, tr('List', 'Lista'), Ic.list)],
                value: columns,
                onChanged: (v) => s.setSetting('upcomingColumns', v),
              ),
            ),
          ],
          if (_start != today) SoftButton(label: tr('Today', 'Hoy'), onTap: () => setState(() => _start = today)),
          SoftButton(icon: Ic.chevronLeft, tooltip: tr('Previous week', 'Semana anterior'), onTap: () => setState(() => _start = addDays(_start, -7))),
          SoftButton(icon: Ic.chevronRight, tooltip: tr('Next week', 'Semana siguiente'), onTap: () => setState(() => _start = addDays(_start, 7))),
        ],
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: columns
              ? EdgeFade(
                  key: const ValueKey('cols'),
                  horizontal: true,
                  top: 60,
                  bottom: 160,
                  child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
                  itemCount: days.length,
                  itemBuilder: (_, i) {
                    final d = days[i];
                    final items = on(d);
                    final total = items.length;
                    final doneN = items.where((t) => !t.isOpen).length;
                    // Un día vacío se pliega a una tira; se abre al tocarlo o al arrastrar algo encima.
                    final folded = items.isEmpty && d != today && !_opened.contains(d);
                    return DragTarget<String>(
                      onAcceptWithDetails: (det) => _drop(s, det.data, d),
                      builder: (ctx, cand, _) {
                        final slim = folded && cand.isEmpty;
                        return AnimatedContainer(
                          duration: reduceMotion ? Duration.zero : Mo.panel,
                          curve: Mo.move,
                          width: slim ? 58 : 282,
                          margin: const EdgeInsets.only(right: 8),
                          clipBehavior: Clip.hardEdge,
                          decoration: BoxDecoration(
                            color: cand.isNotEmpty ? C.s3 : (d == today ? C.s1 : (slim ? Colors.transparent : const Color(0x33000000))),
                            borderRadius: BorderRadius.circular(R.xl),
                          ),
                          child: slim
                              ? _FoldedDay(day: d, onTap: () => setState(() => _opened.add(d)))
                              : OverflowBox(
                                  minWidth: 282,
                                  maxWidth: 282,
                                  alignment: Alignment.topLeft,
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(8, 4, 6, 12),
                                        child: Row(children: [
                                          Flexible(
                                            child: Text(_dayName(d, today),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, letterSpacing: -.3, color: C.text)),
                                          ),
                                          const SizedBox(width: Sp.sm),
                                          Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d),
                                              style: const TextStyle(color: C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
                                          const SizedBox(width: Sp.md),
                                          if (total == 0)
                                            const Spacer()
                                          else
                                            Expanded(
                                              child: Tooltip(
                                                message: tr('$doneN of $total done', '$doneN de $total hechas'),
                                                child: Align(
                                                  alignment: Alignment.centerRight,
                                                  child: total > 8
                                                      ? Text('$doneN/$total', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint))
                                                      : SizedBox(width: total * 9 - 4, child: DotTrack.count(doneN, total)),
                                                ),
                                              ),
                                            ),
                                        ]),
                                      ),
                                      Expanded(
                                        child: EdgeFade(
                                          top: 12,
                                          bottom: 40,
                                          child: ListView(padding: const EdgeInsets.only(bottom: Sp.xl), children: [
                                            for (final t in items) TaskTile(key: ValueKey(t.id), task: t, card: true, showDate: false, draggable: true, reorder: false),
                                            QuickAdd(sel: const Sel.smart(SmartList.inbox), day: d, compact: true, hint: tr('Add', 'Añadir')),
                                          ]),
                                        ),
                                      ),
                                    ]),
                                  ),
                                ),
                        );
                      },
                    );
                  },
                ))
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
                              Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d),
                                  maxLines: 1, style: const TextStyle(color: C.muted, fontSize: Fs.sm, fontFeatures: [FontFeature.tabularFigures()])),
                            ]);
                            if (!nav.wide) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: Sp.sm),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  MLabel(_dayName(d, today), count: items.isEmpty ? null : items.length, trailing: Text(DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d), style: const TextStyle(fontSize: Fs.sm, color: C.faint))),
                                  AnimatedContainer(
                                    duration: MMo.base,
                                    decoration: BoxDecoration(color: cand.isNotEmpty ? M.card2 : M.card, borderRadius: BorderRadius.circular(M.radius)),
                                    clipBehavior: Clip.antiAlias,
                                    padding: EdgeInsets.symmetric(vertical: items.isEmpty ? 6 : 0),
                                    child: items.isEmpty
                                        ? Padding(padding: EdgeInsets.fromLTRB(Sp.lg, 10, Sp.lg, 10), child: Text(tr('Nothing for now. Tap + to add something.', 'Nada por ahora. Toca + para apuntar algo.'), style: TextStyle(fontSize: Fs.md, color: C.faint)))
                                        : Column(children: [for (final t in items) TaskTile(key: ValueKey(t.id), task: t, showDate: false)]),
                                  ),
                                ]),
                              );
                            }
                            final list = Column(children: [
                              for (final t in items) TaskTile(key: ValueKey(t.id), task: t, card: true, showDate: false, draggable: true, reorder: false),
                              if (items.isEmpty) QuickAdd(sel: const Sel.smart(SmartList.inbox), day: d, compact: true, hint: tr('Nothing today. Add…', 'Nada hoy. Añadir…')),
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

/// Un día sin nada, plegado: la fecha de pie y un aro discontinuo de puntos esperando algo.
class _FoldedDay extends StatelessWidget {
  const _FoldedDay({required this.day, required this.onTap});
  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('Free. Tap to add something', 'Libre. Toca para apuntar algo'),
        child: Hover(
          onTap: onTap,
          r: R.xl,
          scale: 1,
          color: Colors.transparent,
          builder: (h) => Padding(
            padding: const EdgeInsets.only(top: 13),
            child: Column(children: [
              Text(toBeginningOfSentenceCase(DateFormat('EEE', Lang.code).format(day).replaceAll('.', '')),
                  maxLines: 1, softWrap: false, style: TextStyle(fontSize: Fs.xs, height: 1.2, fontWeight: FontWeight.w500, color: h ? C.text2 : C.dim)),
              const SizedBox(height: 4),
              Text('${day.day}', style: TextStyle(fontSize: Fs.lg, height: 1.2, fontWeight: FontWeight.w600, color: h ? C.text : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(height: Sp.md),
              Expanded(child: CustomPaint(painter: _DotDrop(h ? C.muted : C.dim.withValues(alpha: .5)), child: const SizedBox(width: 2))),
              const SizedBox(height: Sp.lg),
            ]),
          ),
        ),
      );
}

class _DotDrop extends CustomPainter {
  const _DotDrop(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = (size.height / 11).floor();
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(Offset(size.width / 2, i * 11 + 2), 1.2, Paint()..color = color.withValues(alpha: color.a * (1 - i / n)));
    }
  }

  @override
  bool shouldRepaint(_DotDrop o) => o.color != color;
}
