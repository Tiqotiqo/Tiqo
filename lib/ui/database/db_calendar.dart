import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/models.dart' show dateOnly;
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import 'db_actions.dart';
import 'db_cells.dart';

class DbCalendar extends StatefulWidget {
  const DbCalendar({super.key, required this.db, required this.view, required this.rows, this.embedded = false});
  final Database db;
  final DbView view;
  final List<DbRow> rows;
  final bool embedded;

  @override
  State<DbCalendar> createState() => _DbCalendarState();
}

class _DbCalendarState extends State<DbCalendar> {
  late DateTime _day = dateOnly(DateTime.now());
  late DateTime _month = DateTime(_day.year, _day.month);
  int _dir = 1;

  Database get db => widget.db;
  DbView get view => widget.view;

  void _go(int by) {
    haptic();
    final today = dateOnly(DateTime.now());
    setState(() {
      _dir = by;
      _month = DateTime(_month.year, _month.month + by);
      _day = _month.year == today.year && _month.month == today.month ? today : _month;
    });
  }

  void _today() {
    final d = dateOnly(DateTime.now()), m = DateTime(d.year, d.month);
    setState(() {
      _dir = m.isBefore(_month) ? -1 : 1;
      _month = m;
      _day = d;
    });
  }

  void _put(DbRow r, DbProp p, DateTime? d) {
    final v = r.cells[p.id];
    if (d == null) {
      r.cells.remove(p.id);
    } else {
      r.cells[p.id] = '${dayKey(d)}${v is String && v.length > 10 ? v.substring(10) : ''}';
    }
    haptic(true);
    saveDb(db, r);
  }

  void _add(DbProp p, {DateTime? day}) {
    view.dateProp ??= p.id;
    addRow(context, db, view, day: day, open: true);
  }

  Color _color(DbRow r) {
    for (final p in db.props.where((p) => p.type == PropType.select)) {
      final o = p.option(r.cells[p.id]);
      if (o != null) return Color(o.color);
    }
    return C.muted;
  }

  @override
  Widget build(BuildContext context) {
    final p = db.prop(view.dateProp) ?? db.props.where((p) => p.type == PropType.date).firstOrNull;
    if (p == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('A calendar needs a Date property to know the day of each row.', 'Un calendario necesita una propiedad de fecha para saber el día de cada fila.'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
            const SizedBox(height: Sp.md),
            Btn(tr('Add Date', 'Añadir Fecha'), icon: Ic.plus, onTap: () {
              view.dateProp = db.addProp(PropType.date, name: tr('Date', 'Fecha')).id;
              saveDb(db);
            }),
          ]),
        ),
      );
    }
    final days = rowsByDay(p, widget.rows);
    final loose = [for (final r in widget.rows) if (r.cells[p.id] == null) r];
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 600;
      final side = widget.embedded ? 0.0 : pageSide(context);
      final ws = AppState.instance.weekStart;
      final weeks = (((_month.weekday - ws) % 7 + DateTime(_month.year, _month.month + 1, 0).day) / 7).ceil();
      final grid = _swap(_grid(p, days, wide, weeks, ws));
      if (!wide) {
        final list = [
          _head(false),
          SizedBox(height: 34 + weeks * 48.0, child: grid),
          const SizedBox(height: Sp.lg),
          ..._list(p, toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(_day)), days[dayKey(_day)] ?? const [], onAdd: () => _add(p, day: _day)),
          if (loose.isNotEmpty) ...[const SizedBox(height: Sp.lg), ..._list(p, tr('No date', 'Sin fecha'), loose)],
        ];
        if (widget.embedded) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: list);
        return EdgeFade(child: ListView(padding: EdgeInsets.fromLTRB(side, 0, side, 120), children: list));
      }
      final tray = loose.isEmpty ? null : _tray(p, loose);
      if (widget.embedded) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          _head(true),
          if (tray != null) ...[tray, const SizedBox(height: Sp.sm)],
          SizedBox(height: 34 + weeks * 84.0, child: grid),
          const SizedBox(height: Sp.xs),
        ]);
      }
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 0, side, Sp.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _head(true),
          if (tray != null) ...[tray, const SizedBox(height: Sp.sm)],
          Expanded(child: grid),
        ]),
      );
    });
  }

  Widget _head(bool wide) {
    final now = DateTime.now();
    final here = _month.year == now.year && _month.month == now.month;
    return Padding(
      padding: const EdgeInsets.only(bottom: Sp.sm),
      child: Row(children: [
        Expanded(
          child: Text(toBeginningOfSentenceCase(DateFormat('MMMM y', Lang.code).format(_month)),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
        ),
        if (!here) Btn(tr('Today', 'Hoy'), ghost: true, dense: true, onTap: _today),
        IconBtn(Ic.chevronLeft, size: wide ? 30 : 40, iconSize: 16, tip: tr('Previous month', 'Mes anterior'), onTap: () => _go(-1)),
        IconBtn(Ic.chevronRight, size: wide ? 30 : 40, iconSize: 16, tip: tr('Next month', 'Mes siguiente'), onTap: () => _go(1)),
      ]),
    );
  }

  Widget _swap(Widget grid) => GestureDetector(
        onHorizontalDragEnd: (e) {
          final v = e.primaryVelocity ?? 0;
          if (v.abs() > 200) _go(v < 0 ? 1 : -1);
        },
        child: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : Mo.slow,
          reverseDuration: reduceMotion ? Duration.zero : Mo.fast,
          switchInCurve: Mo.enter,
          layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
          transitionBuilder: (w, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: Offset(.03 * _dir, 0), end: Offset.zero).animate(a), child: w)),
          child: KeyedSubtree(key: ValueKey(_month), child: grid),
        ),
      );

  Widget _grid(DbProp p, Map<String, List<DbRow>> days, bool wide, int weeks, int ws) {
    final lead = (_month.weekday - ws) % 7;
    final month = _month;
    DateTime at(int i) => DateTime(month.year, month.month, 1 - lead + i);
    return Container(
      decoration: sqBox(color: C.light ? C.s2 : C.s3, r: R.lg),
      foregroundDecoration: C.light ? BoxDecoration(borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line)) : null,
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        SizedBox(
          height: 34,
          child: Row(children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Center(
                  child: Text(wide ? toBeginningOfSentenceCase(DateFormat('EEE', Lang.code).format(at(i)).replaceAll('.', '')) : weekdayShort[(ws - 1 + i) % 7],
                      maxLines: 1, style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
                ),
              ),
          ]),
        ),
        for (var w = 0; w < weeks; w++)
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: DragTarget<DbRow>(
                    onWillAcceptWithDetails: (d) => db.rows.contains(d.data),
                    onAcceptWithDetails: (d) => _put(d.data, p, at(w * 7 + i)),
                    builder: (context, cand, _) => _Cell(
                      day: at(w * 7 + i),
                      inMonth: at(w * 7 + i).month == month.month,
                      picked: !wide && at(w * 7 + i) == _day,
                      over: cand.isNotEmpty,
                      wide: wide,
                      line: wide,
                      last: i == 6,
                      rows: days[dayKey(at(w * 7 + i))] ?? const [],
                      color: _color,
                      chip: (r) => _chip(p, r),
                      onTap: wide ? null : () => setState(() => _day = at(w * 7 + i)),
                      onAdd: () => _add(p, day: at(w * 7 + i)),
                      onMore: (pos) => _more(p, at(w * 7 + i), pos),
                    ),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }

  Future<void> _more(DbProp p, DateTime d, Offset at) async {
    final rows = rowsByDay(p, widget.rows)[dayKey(d)] ?? const <DbRow>[];
    final id = await menuAt<String>(context, at, [for (final r in rows) MenuOpt(r.id, _name(r), icon: Ic.dot, color: _color(r))],
        title: toBeginningOfSentenceCase(DateFormat('EEEE d', Lang.code).format(d)));
    final r = id == null ? null : db.row(id);
    if (r != null && mounted) await openRow(context, db, r, among: rows);
  }

  String _name(DbRow r) => db.rowTitle(r).isEmpty ? tr('Untitled', 'Sin título') : db.rowTitle(r);

  Widget _chip(DbProp p, DbRow r, {double? width}) {
    Widget face(bool hot) => Container(
          width: width,
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(color: hot ? C.picked : (C.light ? C.fillHot : C.s7), borderRadius: BorderRadius.circular(R.xs)),
          child: Row(mainAxisSize: width == null ? MainAxisSize.max : MainAxisSize.min, children: [
            Container(width: 6, height: 6, decoration: BoxDecoration(color: _color(r), shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Expanded(child: Text(_name(r), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, height: 1.1, color: C.text2))),
          ]),
        );
    final chip = GestureDetector(
      onSecondaryTapUp: (d) => rowMenu(context, db, r, d.globalPosition, among: widget.rows),
      child: Hover(onTap: () => openRow(context, db, r, among: widget.rows), r: R.xs, hoverColor: Colors.transparent, builder: face),
    );
    final lifted = Material(type: MaterialType.transparency, child: SizedBox(width: width ?? 150, child: face(true)));
    return touchUI(context)
        ? LongPressDraggable<DbRow>(data: r, feedback: lifted, childWhenDragging: Opacity(opacity: .3, child: face(false)), child: chip)
        : Draggable<DbRow>(data: r, feedback: lifted, childWhenDragging: Opacity(opacity: .3, child: face(false)), child: chip);
  }

  Widget _tray(DbProp p, List<DbRow> loose) => DragTarget<DbRow>(
        onWillAcceptWithDetails: (d) => d.data.cells[p.id] != null,
        onAcceptWithDetails: (d) => _put(d.data, p, null),
        builder: (context, cand, _) => AnimatedContainer(
          duration: Mo.fast,
          height: 40,
          decoration: BoxDecoration(color: cand.isEmpty ? C.s3 : C.active, borderRadius: BorderRadius.circular(R.md)),
          child: Row(children: [
            const SizedBox(width: Sp.md),
            Text(tr('No date', 'Sin fecha'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
            const SizedBox(width: Sp.md),
            Expanded(
              child: EdgeFade(
                horizontal: true,
                top: 16,
                bottom: 32,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(right: Sp.md),
                  itemCount: loose.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => Center(child: _chip(p, loose[i], width: 150)),
                ),
              ),
            ),
          ]),
        ),
      );

  List<Widget> _list(DbProp p, String title, List<DbRow> rows, {VoidCallback? onAdd}) => [
        Padding(
          padding: const EdgeInsets.only(bottom: Sp.xs),
          child: Row(children: [
            Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted))),
            if (onAdd != null) IconBtn(Ic.plus, size: 36, iconSize: 16, tip: tr('Add here', 'Añadir aquí'), onTap: onAdd),
          ]),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.sm),
            child: Text(tr('Nothing on this day.', 'Nada este día.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.dim)),
          ),
        for (final r in rows)
          GestureDetector(
            onLongPressStart: (d) => rowMenu(context, db, r, d.globalPosition, among: rows),
            child: Hover(
              r: R.md,
              onTap: () => openRow(context, db, r, among: rows),
              padding: const EdgeInsets.symmetric(vertical: 13),
              builder: (_) => Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: _color(r), shape: BoxShape.circle)),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(_name(r), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text))),
              ]),
            ),
          ),
      ];
}

class _Cell extends StatefulWidget {
  const _Cell({
    required this.day,
    required this.inMonth,
    required this.picked,
    required this.over,
    required this.wide,
    required this.line,
    required this.last,
    required this.rows,
    required this.color,
    required this.chip,
    required this.onTap,
    required this.onAdd,
    required this.onMore,
  });
  final DateTime day;
  final bool inMonth, picked, over, wide, line, last;
  final List<DbRow> rows;
  final Color Function(DbRow) color;
  final Widget Function(DbRow) chip;
  final VoidCallback? onTap;
  final VoidCallback onAdd;
  final ValueChanged<Offset> onMore;

  @override
  State<_Cell> createState() => _CellState();
}

class _CellState extends State<_Cell> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final today = w.day == dateOnly(DateTime.now());
    final size = w.wide ? 24.0 : 30.0;
    final number = AnimatedContainer(
      duration: Mo.fast,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: today ? C.primary : (w.picked ? C.s7 : Colors.transparent), shape: BoxShape.circle),
      child: Text('${w.day.day}',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: w.wide ? Fs.xs : Fs.md,
            fontWeight: today || w.picked ? FontWeight.w700 : FontWeight.w500,
            color: today ? C.onPrimary : (w.picked ? C.text : (w.inMonth ? C.muted : C.dim)),
            fontFeatures: const [FontFeature.tabularFigures()],
          )),
    );
    if (!w.wide) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          haptic();
          w.onTap?.call();
        },
        child: AnimatedContainer(
          duration: Mo.fast,
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(color: w.over ? C.active : Colors.transparent, borderRadius: BorderRadius.circular(R.sm)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            number,
            const SizedBox(height: 3),
            SizedBox(
              height: 5,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final (i, r) in w.rows.take(3).indexed)
                  Container(width: 5, height: 5, margin: EdgeInsets.only(left: i == 0 ? 0 : 3), decoration: BoxDecoration(color: w.color(r), shape: BoxShape.circle)),
              ]),
            ),
          ]),
        ),
      );
    }
    return MouseRegion(
      onEnter: (_) => setState(() => _hot = true),
      onExit: (_) => setState(() => _hot = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: w.onAdd,
        child: Container(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: C.lineSoft), right: BorderSide(color: w.last ? Colors.transparent : C.lineSoft))),
          child: AnimatedContainer(
            duration: Mo.fast,
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(color: w.over ? C.active : (_hot ? C.lineSoft : Colors.transparent), borderRadius: BorderRadius.circular(R.sm)),
            child: LayoutBuilder(builder: (context, c) {
              final fit = max(0, ((c.maxHeight - 26) / 25).floor());
              final show = w.rows.length <= fit ? w.rows.length : max(0, fit - 1);
              final more = w.rows.length - show;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  height: min(24, c.maxHeight),
                  child: Row(children: [
                    number,
                    const Spacer(),
                    if (more > 0 && fit == 0) Text('+$more', style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w600, color: C.faint)),
                    AnimatedOpacity(duration: Mo.fast, opacity: _hot ? 1 : 0, child: IconBtn(Ic.plus, size: 24, iconSize: 14, tip: tr('Add here', 'Añadir aquí'), onTap: w.onAdd)),
                  ]),
                ),
                for (final r in w.rows.take(show)) Padding(padding: const EdgeInsets.only(top: 3), child: w.chip(r)),
                if (more > 0 && fit > 0)
                  Builder(
                    builder: (bc) => Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Hover(
                        r: R.xs,
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        onTap: () => w.onMore(belowOf(bc)),
                        builder: (h) => Text(tr('$more more', '$more más'), maxLines: 1, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.xs, height: 1.2, fontWeight: FontWeight.w600, color: h ? C.text2 : C.faint)),
                      ),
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
