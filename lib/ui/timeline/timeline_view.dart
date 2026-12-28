import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../kit.dart';
import '../../mobile/m_kit.dart' show M;
import '../tasks/priority_mark.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_fx.dart' show TaskSpot, finishTask;
import '../../app/lang.dart';
import '../calendar/blocks.dart' show Paint2;
import '../motion/motion.dart' show StrikeText;
import '../../app/theme.dart' show appFont;
import '../../app/nav.dart';
import '../tasks/quick_add.dart';

class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.tasks, this.sections = const [], this.listId});
  final List<Task> tasks;

  final List<Section> sections;

  final String? listId;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

const _rowH = 32.0;
const _headH = 52.0;
const _barH = 22.0;
final _labels = {'move': tr('Move in the timeline', 'Mover en el cronograma'), 'start': tr('Change start', 'Cambiar inicio'), 'end': tr('Change end', 'Cambiar fin'), 'link': tr('Link tasks', 'Unir tareas')};

const _zooms = {'day': 40.0, 'week': 16.0, 'month': 5.0};

enum _Kind { group, task }

class _Row {
  _Row.group(this.key, this.label, this.color, this.count) : kind = _Kind.group, task = null;
  _Row.task(this.task, this.key, this.color) : kind = _Kind.task, label = '', count = 0;
  final _Kind kind;
  final Task? task;
  final String key;
  final String label;
  final Color color;
  final int count;
}

class _TimelineViewState extends State<TimelineView> with TickerProviderStateMixin {
  final _h = ScrollController();
  final _head = ScrollController();
  final _v = ScrollController();
  final _left = ScrollController();
  final Set<String> _collapsed = {};
  late final AnimationController _zoomAnim = AnimationController(vsync: this, duration: const Duration(milliseconds: 360));
  late final AnimationController _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 120));
  double _zoomFrom = _zooms['week']!;
  double _zoomTo = _zooms['week']!;
  DateTime? _anchor;
  double _anchorX = 0;
  bool _jumped = false;

  String? _dragId;
  String _dragMode = 'move';
  double _dragPx = 0;
  double _settleFrom = 0, _settleTo = 0;

  String? _linkFrom;
  Offset? _linkAt;

  int? _newA, _newB;
  String? _newSection;

  int _hoverRow = -1;
  double? _hoverX;
  String? _hoverBar;
  String? _message;
  bool _messageBad = false;
  int _made = 0;

  @override
  void initState() {
    super.initState();
    final z = _zooms[AppState.instance.setting('timelineZoom', 'week')] ?? _zooms['week']!;
    _zoomFrom = _zoomTo = z;
    _h.addListener(() {
      if (_head.hasClients && _head.offset != _h.offset) _head.jumpTo(_h.offset);
    });
    _v.addListener(() {
      if (_left.hasClients && _left.offset != _v.offset) _left.jumpTo(_v.offset);
    });
    _left.addListener(() {
      if (_v.hasClients && _v.offset != _left.offset) _v.jumpTo(_left.offset);
    });
    _zoomAnim.addListener(_keepAnchor);
    _settle.addListener(() => setState(() => _dragPx = lerpDouble(_settleFrom, _settleTo, Mo.enter.transform(_settle.value))!));
  }

  @override
  void dispose() {
    _h.dispose();
    _head.dispose();
    _v.dispose();
    _left.dispose();
    _zoomAnim.dispose();
    _settle.dispose();
    super.dispose();
  }

  double get _dw => lerpDouble(_zoomFrom, _zoomTo, Mo.move.transform(_zoomAnim.isAnimating ? _zoomAnim.value : 1))!;

  String get _zoomKey => _zooms.entries.firstWhere((e) => e.value == _zoomTo, orElse: () => _zooms.entries.elementAt(1)).key;

  DateTime _first = DateTime(2000);
  void _keepAnchor() {
    if (_anchor == null || !_h.hasClients) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_h.hasClients || _anchor == null) return;
      final x = _days(_first, _anchor!) * _dw - _anchorX;
      _h.jumpTo(x.clamp(0, _h.position.maxScrollExtent));
    });
  }

  void _setZoom(String key) {
    final to = _zooms[key]!;
    if (to == _zoomTo) return;
    if (_h.hasClients) {
      _anchorX = _h.position.viewportDimension / 2;
      _anchor = _plus(_first, ((_h.offset + _anchorX) / _dw).floor());
    }
    _zoomFrom = _dw;
    _zoomTo = to;
    AppState.instance.setSetting('timelineZoom', key);
    _zoomAnim.forward(from: 0);
  }

  void _goToday() {
    if (!_h.hasClients) return;
    final x = _days(_first, dateOnly(DateTime.now())) * _dw - _h.position.viewportDimension * .3;
    _h.animateTo(x.clamp(0, _h.position.maxScrollExtent), duration: const Duration(milliseconds: 320), curve: Mo.settle);
  }

  (DateTime, DateTime) _span(Task t) {
    var s = dateOnly(t.begin!);
    var e = dateOnly(t.due ?? t.begin!);
    if (t.milestone) s = e;
    if (_dragId == t.id) {
      final n = (_dragPx / _dw).round();
      if (_dragMode == 'move') {
        s = _plus(s, n);
        e = _plus(e, n);
      } else if (_dragMode == 'start') {
        s = _plus(s, n);
        if (s.isAfter(e)) s = e;
      } else {
        e = _plus(e, n);
        if (e.isBefore(s)) e = s;
      }
    }
    return (s, e);
  }

  Rect _rect(Task t, int row, DateTime first) {
    final (s0, e0) = (dateOnly(t.begin!), dateOnly(t.due ?? t.begin!));
    final s = t.milestone ? e0 : s0;
    var l = _days(first, s) * _dw;
    var r = (_days(first, e0) + 1) * _dw;
    if (t.milestone) {
      final c = (l + r) / 2;
      l = c - 7;
      r = c + 7;
    }
    if (_dragId == t.id) {
      if (_dragMode == 'move') {
        l += _dragPx;
        r += _dragPx;
      } else if (_dragMode == 'start') {
        l = math.min(l + _dragPx, r - _dw * .6);
      } else {
        r = math.max(r + _dragPx, l + _dw * .6);
      }
    }
    final top = row * _rowH + (_rowH - _barH) / 2;
    return Rect.fromLTRB(l, top, r, top + _barH);
  }

  double _progress(Task t) {
    if (t.isDone) return 1;
    if (t.checklist.isNotEmpty) return t.checklist.where((c) => c.done).length / t.checklist.length;
    final subs = AppState.instance.subtasksOf(t.id);
    if (subs.isNotEmpty) return subs.where((x) => x.isDone).length / subs.length;
    return 0;
  }

  bool _measured(Task t) => t.isDone || t.checklist.isNotEmpty || AppState.instance.subtasksOf(t.id).isNotEmpty;

  void _commit(Task t) {
    final n = (_dragPx / _dw).round();
    final mode = _dragMode;
    setState(() {
      _dragId = null;
      _dragPx = 0;
    });
    if (n == 0) return;
    AppState.instance.update(t, (t) {
      final b = t.begin!;
      final e = t.due ?? b;
      var start = DateTime(b.year, b.month, b.day + (mode == 'end' ? 0 : n));
      var end = DateTime(e.year, e.month, e.day + (mode == 'start' ? 0 : n), e.hour, e.minute);
      if (dateOnly(end).isBefore(start)) end = DateTime(start.year, start.month, start.day, e.hour, e.minute);
      if (start.isAfter(dateOnly(end))) start = dateOnly(end);
      t.due = end;
      t.start = t.milestone || dateOnly(start) == dateOnly(end) ? null : start;
    }, label: _labels[mode]!);
    _made++;
    final (s, e) = (dateOnly(t.begin!), dateOnly(t.due!));
    final days = _days(s, e) + 1;
    _say(t.milestone || days == 1 ? '«${t.title}»: ${_d(e)}' : tr('"${t.title}": ${_d(s)} → ${_d(e)} · $days days', '«${t.title}»: ${_d(s)} → ${_d(e)} · $days días'));
  }

  void _endDrag(Task t) {
    final target = (_dragPx / _dw).round() * _dw;
    _settleFrom = _dragPx;
    _settleTo = target;
    _settle.forward(from: 0).whenComplete(() => _commit(t));
  }

  Future<void> _create(DateTime start, DateTime end) async {
    final title = await askText(context, tr('New task', 'Nueva tarea'), hint: tr('Task name', 'Nombre de la tarea'), ok: tr('Create', 'Crear'));
    if (title == null || !mounted) return;
    final now = DateTime.now();
    AppState.instance.addTask(Task(
      id: newId(),
      title: title,
      listId: widget.listId,
      sectionId: _newSection,
      start: dateOnly(start) == dateOnly(end) ? null : start,
      due: end,
      createdAt: now,
      updatedAt: now,
    ));
    _say(dateOnly(start) == dateOnly(end) ? tr('"$title" created on ${_d(end)}', '«$title» creada el ${_d(end)}') : tr('"$title" created: ${_d(start)} → ${_d(end)}', '«$title» creada: ${_d(start)} → ${_d(end)}'));
  }

  void _say(String m, {bool bad = false}) => setState(() {
        _message = m;
        _messageBad = bad;
      });

  bool get _canUndo => _made > 0 && _labels.values.contains(AppState.instance.undoLabel);

  void _undo() {
    if (!_canUndo) return;
    final label = AppState.instance.undoLabel;
    AppState.instance.undo();
    _made--;
    _say(tr('Undone: ${label!.toLowerCase()}', 'Deshecho: ${label.toLowerCase()}'));
  }

  void _reset() {
    var n = 0;
    while (_canUndo) {
      AppState.instance.undo();
      _made--;
      n++;
    }
    _made = 0;
    if (n > 0) _say(n == 1 ? tr('Timeline restored (1 change undone)', 'Cronograma como estaba (1 cambio deshecho)') : tr('Timeline restored ($n changes undone)', 'Cronograma como estaba ($n cambios deshechos)'));
  }

  void _link(Task from, Task to) {
    if (from.id == to.id || to.dependsOn.contains(from.id) || _reaches(from, to.id)) {
      _say(tr('Can\'t link them: it would make a loop', 'No se pueden unir: se formaría un círculo'), bad: true);
      return;
    }
    AppState.instance.update(to, (t) => t.dependsOn.add(from.id), label: _labels['link']!);
    _made++;
    _say(tr('"${to.title}" now depends on "${from.title}"', '«${to.title}» depende ahora de «${from.title}»'));
  }

  bool _reaches(Task from, String id, [Set<String>? seen]) {
    seen ??= {};
    for (final d in from.dependsOn) {
      if (d == id) return true;
      if (!seen.add(d)) continue;
      final t = AppState.instance.tasks[d];
      if (t != null && _reaches(t, id, seen)) return true;
    }
    return false;
  }

  Future<void> _menu(BuildContext context, Task t, Offset at) async {
    final s = AppState.instance;
    final v = await menuAt<String>(context, at, [
      MenuOpt('open', tr('Open', 'Abrir'), icon: Ic.squarePen),
      MenuOpt('done', t.isDone ? tr('Reopen', 'Reabrir') : tr('Complete', 'Completar'), icon: Ic.circleCheck),
      MenuOpt('milestone', t.milestone ? tr('Remove milestone', 'Quitar hito') : tr('Turn into milestone', 'Convertir en hito'), icon: Ic.flag, divider: true),
      if (t.dependsOn.isNotEmpty) MenuOpt('unlink', t.dependsOn.length == 1 ? tr('Remove the dependency', 'Quitar la dependencia') : tr('Remove ${t.dependsOn.length} dependencies', 'Quitar ${t.dependsOn.length} dependencias'), icon: Ic.link),
    ]);
    if (!context.mounted || v == null) return;
    switch (v) {
      case 'open':
        openTask(context, t);
      case 'done':
        finishTask(context, t);
      case 'milestone':
        s.update(t, (t) {
          t.milestone = !t.milestone;
          if (t.milestone) t.start = null;
        }, label: t.milestone ? tr('Remove milestone', 'Quitar hito') : tr('Turn into milestone', 'Convertir en hito'));
      case 'unlink':
        s.update(t, (t) => t.dependsOn.clear(), label: tr('Remove dependencies', 'Quitar dependencias'));
    }
  }

  static String _d(DateTime d) => DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', '');

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final dw = _dw;
    final all = widget.tasks.where((t) => !t.isNote && (t.parentId == null || t.begin != null)).toList();
    final byId = {for (final t in all) t.id: t};

    final secIds = {for (final x in widget.sections) x.id};
    final canSection = widget.sections.isNotEmpty;
    var group = s.setting<String>('timelineGroup', canSection ? 'section' : 'list');
    if (group == 'section' && !canSection) group = 'list';
    final groups = <String, List<Task>>{};
    final names = <String, String>{};
    final colors = <String, Color>{};
    final undated = <Task>[];
    for (final t in all) {
      if (t.begin == null) {
        if (t.shownOpen) undated.add(t);
        continue;
      }
      String key;
      if (group == 'section') {
        key = secIds.contains(t.sectionId) ? t.sectionId! : '_none';
        names[key] = key == '_none' ? tr('No section', 'Sin sección') : widget.sections.firstWhere((x) => x.id == key).name;
        final i = widget.sections.indexWhere((x) => x.id == key);
        colors[key] = i < 0 ? _soft(s.colorOf(t)) : _phase(i);
      } else if (group == 'list') {
        final l = s.listOf(t);
        key = l?.id ?? '_inbox';
        names[key] = l?.name ?? tr('Inbox', 'Bandeja');
        colors[key] = _soft(s.colorOf(t));
      } else {
        key = '_all';
      }
      (groups[key] ??= []).add(t);
    }
    int byBegin(Task a, Task b) {
      final c = a.begin!.compareTo(b.begin!);
      return c != 0 ? c : a.order.compareTo(b.order);
    }

    final order = groups.keys.toList()
      ..sort((a, b) {
        if (group == 'section') {
          final ia = widget.sections.indexWhere((x) => x.id == a), ib = widget.sections.indexWhere((x) => x.id == b);
          return (ia < 0 ? 999 : ia).compareTo(ib < 0 ? 999 : ib);
        }
        return groups[a]!.map((t) => t.begin!).reduce((x, y) => x.isBefore(y) ? x : y).compareTo(groups[b]!.map((t) => t.begin!).reduce((x, y) => x.isBefore(y) ? x : y));
      });
    final rows = <_Row>[];
    for (final k in order) {
      final list = groups[k]!..sort(byBegin);
      if (group != 'none') rows.add(_Row.group(k, names[k] ?? '', colors[k] ?? C.muted, list.length));
      if (!_collapsed.contains(k)) {
        for (final t in list) {
          rows.add(_Row.task(t, k, group == 'section' ? colors[k]! : _soft(s.colorOf(t))));
        }
      }
    }
    if (undated.isNotEmpty) {
      rows.add(_Row.group('_undated', tr('No date', 'Sin fecha'), C.faint, undated.length));
      if (!_collapsed.contains('_undated')) {
        for (final t in undated..sort((a, b) => a.order.compareTo(b.order))) {
          rows.add(_Row.task(t, '_undated', s.colorOf(t)));
        }
      }
    }
    final rowOf = {for (var i = 0; i < rows.length; i++) if (rows[i].task != null) rows[i].task!.id: i};

    var first = _plus(today, -60);
    var last = _plus(today, 200);
    for (final t in all) {
      final b = t.begin, e = t.due;
      if (b != null && dateOnly(b).isBefore(_plus(first, 14))) first = _plus(dateOnly(b), -21);
      if (e != null && dateOnly(e).isAfter(_plus(last, -30))) last = _plus(dateOnly(e), 45);
    }
    first = _plus(first, -(first.weekday - 1));
    _first = first;
    final days = _days(first, last) + 1;
    if (!_jumped) {
      _jumped = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _goToday();
        final i = rows.indexWhere((r) => r.task != null && r.task!.isOpen);
        if (i > 3 && _v.hasClients) _v.jumpTo(((i - 2) * _rowH).clamp(0, _v.position.maxScrollExtent));
      });
    }

    final conflicts = <(Task, Task)>[];
    for (final t in all) {
      if (t.begin == null) continue;
      for (final d in t.dependsOn) {
        final p = byId[d] ?? s.tasks[d];
        if (p == null || p.begin == null || p.inTrash) continue;
        if (_span(t).$1.isBefore(_span(p).$2) || (_span(t).$1 == _span(p).$2 && !p.milestone && !t.milestone)) {
          conflicts.add((p, t));
        }
      }
    }
    final bad = {for (final (_, t) in conflicts) t.id};
    final badLinks = {for (final (p, t) in conflicts) '${p.id}>${t.id}'};
    final live = _dragId == null ? null : conflicts.where((c) => c.$1.id == _dragId || c.$2.id == _dragId).firstOrNull;

    final links = <_Link>[];
    for (final t in all) {
      final ti = rowOf[t.id];
      if (ti == null || t.begin == null) continue;
      for (final d in t.dependsOn) {
        final pi = rowOf[d];
        final p = byId[d];
        if (pi == null || p == null || p.begin == null) continue;
        final a = _rect(p, pi, first), b = _rect(t, ti, first);
        final hot = _hoverBar == p.id || _hoverBar == t.id || _dragId == p.id || _dragId == t.id;
        links.add(_Link(a, b, badLinks.contains('${p.id}>${t.id}'), hot));
      }
    }

    final done = all.where((t) => t.begin != null).toList();
    final pct = done.isEmpty ? 0 : (done.map(_progress).reduce((a, b) => a + b) / done.length * 100).round();
    final wide = MediaQuery.sizeOf(context).width > 760;
    final leftW = wide ? 272.0 : 160.0;
    final canvasW = days * dw;
    final canvasH = math.max(rows.length * _rowH, 1.0);

    if (rows.isEmpty) {
      return Column(children: [
        _toolbar(context, 0, 0, group, canSection),
        Expanded(child: EmptyState(icon: Ic.timeline, title: tr('Your tasks along time', 'Tus tareas, a lo largo del tiempo'), subtitle: tr('Each task with a date is a bar you can move.', 'Cada tarea con fecha es una barra que se mueve.'), action: Btn(tr('Add a task for today', 'Añadir una tarea para hoy'), icon: Ic.plus, onTap: () => showQuickAddSheet(context, Nav.instance.sel, day: dateOnly(DateTime.now()))))),
      ]);
    }

    String hint;
    var hintBad = false;
    if (live != null) {
      hint = tr('"${live.$2.title}" starts before "${live.$1.title}" ends', '«${live.$2.title}» empieza antes de que acabe «${live.$1.title}»');
      hintBad = true;
    } else if (_dragId != null) {
      final t = byId[_dragId]!;
      final (a, b) = _span(t);
      final n = _days(a, b) + 1;
      hint = t.milestone || n == 1 ? '«${t.title}»: ${_d(b)}' : tr('"${t.title}": ${_d(a)} → ${_d(b)} · $n days', '«${t.title}»: ${_d(a)} → ${_d(b)} · $n días');
    } else if (_linkFrom != null) {
      hint = tr('Drop on another task to make it depend on "${byId[_linkFrom]?.title ?? ''}"', 'Suelta sobre otra tarea para que dependa de «${byId[_linkFrom]?.title ?? ''}»');
    } else if (_message != null) {
      hint = _message!;
      hintBad = _messageBad;
    } else if (conflicts.isNotEmpty) {
      final (p, t) = conflicts.first;
      hint = conflicts.length == 1 ? tr('"${t.title}" starts before "${p.title}" ends', '«${t.title}» empieza antes de que acabe «${p.title}»') : tr('${conflicts.length} tasks start before the previous one ends', '${conflicts.length} tareas empiezan antes de que acabe la anterior');
      hintBad = true;
    } else {
      hint = tr('Drag a bar to move it, its edges to change the dates, or its end dot to link it to another', 'Arrastra una barra para moverla, sus bordes para cambiar las fechas o su punto final para unirla a otra');
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _toolbar(context, done.length, pct, group, canSection),
      SizedBox(
        height: _headH,
        child: Row(children: [
          SizedBox(
            width: leftW,
            child: Padding(
              padding: EdgeInsets.fromLTRB(pageSide(context), 0, Sp.md, 8),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text(tr('${all.where((t) => t.begin != null || t.isOpen).length} tasks', '${all.where((t) => t.begin != null || t.isOpen).length} tareas'),
                    style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ),
          ),
          Expanded(
            child: ClipRect(
              child: SingleChildScrollView(
                controller: _head,
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: SizedBox(width: canvasW, height: _headH, child: CustomPaint(painter: _HeadPainter(first, days, dw, today, _zoomKey, _h))),
              ),
            ),
          ),
        ]),
      ),
      Divider(height: 1, thickness: 1, color: C.lineSoft),
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
        final fullH = math.max(canvasH + _rowH * 3, box.maxHeight);
        final lastSec = order.lastWhere((k) => secIds.contains(k), orElse: () => '');
        _newSection = group == 'section' && lastSec.isNotEmpty ? lastSec : null;
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: leftW,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: ListView.builder(
                controller: _left,
                itemCount: rows.length + 2,
                itemExtent: _rowH,
                padding: EdgeInsets.only(bottom: math.max(0, fullH - (rows.length + 2) * _rowH)),
                itemBuilder: (context, i) => i < rows.length
                    ? _leftRow(context, rows[i], i, bad, today)
                    : i == rows.length
                        ? _newRow(context, today)
                        : Padding(
                            padding: EdgeInsets.only(left: pageSide(context) + 20, right: Sp.md),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(tr('or drag in the space on the right', 'o arrastra en el hueco de la derecha'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.dim, fontSize: Fs.xs)),
                            ),
                          ),
              ),
            ),
          ),
          Container(width: 1, color: C.lineSoft),
          Expanded(
            child: Listener(
              onPointerSignal: (e) {
                if (e is PointerScrollEvent && HardwareKeyboard.instance.isShiftPressed && _h.hasClients) {
                  _h.jumpTo((_h.offset + e.scrollDelta.dy).clamp(0, _h.position.maxScrollExtent));
                }
              },
              child: Scrollbar(
                controller: _h,
                child: SingleChildScrollView(
                  controller: _h,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: canvasW,
                    child: SingleChildScrollView(
                      controller: _v,
                      child: MouseRegion(
                        onHover: (e) => setState(() {
                          _hoverRow = (e.localPosition.dy / _rowH).floor();
                          _hoverX = e.localPosition.dx;
                        }),
                        onExit: (_) => setState(() {
                          _hoverRow = -1;
                          _hoverX = null;
                        }),
                        child: SizedBox(
                          width: canvasW,
                          height: fullH,
                          child: Stack(clipBehavior: Clip.none, children: [
                            Positioned.fill(child: CustomPaint(painter: _GridPainter(first, days, dw, today, _zoomKey, _hoverRow, rows.length))),
                            Positioned(
                              left: 0,
                              right: 0,
                              top: rows.length * _rowH,
                              bottom: 0,
                              child: MouseRegion(
                                cursor: SystemMouseCursors.precise,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onHorizontalDragStart: (d) => setState(() => _newA = _newB = (d.localPosition.dx / _dw).floor()),
                                  onHorizontalDragUpdate: (d) => setState(() => _newB = (d.localPosition.dx / _dw).floor()),
                                  onHorizontalDragEnd: (_) {
                                    final a = math.min(_newA!, _newB!), b = math.max(_newA!, _newB!);
                                    setState(() => _newA = _newB = null);
                                    _create(_plus(first, a), _plus(first, b));
                                  },
                                ),
                              ),
                            ),
                            if (_newA != null && _newB != null) _ghost(first, rows.length),
                            for (var i = 0; i < rows.length; i++)
                              if (rows[i].kind == _Kind.group && rows[i].key != '_undated') _groupBar(groups[rows[i].key]!, i, first),
                            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _LinkPainter(links)))),
                            for (var i = 0; i < rows.length; i++)
                              if (rows[i].task != null && rows[i].task!.begin == null)
                                _undatedRow(rows[i].task!, i, first, canvasW)
                              else if (rows[i].task != null)
                                _bar(context, rows[i].task!, i, first, rows[i].color, bad.contains(rows[i].task!.id), rows, rowOf),
                            if (_linkFrom != null && _linkAt != null && rowOf[_linkFrom] != null)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(painter: _DraftLink(_rect(byId[_linkFrom]!, rowOf[_linkFrom]!, first).centerRight + const Offset(8, 0), _linkAt!)),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]);
        }),
      ),
      _statusBar(hint, hintBad, leftW),
    ]);
  }

  Widget _toolbar(BuildContext context, int count, int pct, String group, bool canSection) {
    if (MediaQuery.sizeOf(context).width < 600) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(M.side, Sp.xs, M.side, Sp.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SegTabs<String>(
            dense: true,
            items: [if (canSection) ('section', tr('Section', 'Sección'), null), ('list', tr('List', 'Lista'), null), ('none', tr('No groups', 'Sin grupos'), null)],
            value: group,
            onChanged: (v) => AppState.instance.setSetting('timelineGroup', v),
          ),
          const SizedBox(height: Sp.sm),
          Row(children: [
            Expanded(
              child: SegTabs<String>(
                dense: true,
                items: [('day', tr('Day', 'Día'), null), ('week', tr('Week', 'Semana'), null), ('month', tr('Month', 'Mes'), null)],
                value: _zoomKey,
                onChanged: _setZoom,
              ),
            ),
            IconBtn(Ic.calendar, tip: tr('Today', 'Hoy'), onTap: _goToday),
            IconBtn(Ic.list, tip: tr('Simple view', 'Vista simple'), onTap: () => AppState.instance.setSetting('timelineStyle', 'simple')),
          ]),
        ]),
      );
    }
    final groups = SegTabs<String>(
      dense: true,
      items: [if (canSection) ('section', tr('Section', 'Sección'), null), ('list', tr('List', 'Lista'), null), ('none', tr('No groups', 'Sin grupos'), null)],
      value: group,
      onChanged: (v) => AppState.instance.setSetting('timelineGroup', v),
    );
    final zoom = SegTabs<String>(
      dense: true,
      items: [('day', tr('Day', 'Día'), null), ('week', tr('Week', 'Semana'), null), ('month', tr('Month', 'Mes'), null)],
      value: _zoomKey,
      onChanged: _setZoom,
    );
    final made = count == 0
        ? const SizedBox()
        : Text(tr('$pct% done', '$pct % hecho'),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()]));
    final simple = IconBtn(Ic.list, tip: tr('Simple view (the classic one)', 'Vista simple (la de siempre)'), size: 32, iconSize: 16, onTap: () => AppState.instance.setSetting('timelineStyle', 'simple'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(kSide, Sp.xs, kSide, Sp.sm),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 660) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: groups)), const SizedBox(width: Sp.md), Expanded(child: made), simple]),
            const SizedBox(height: Sp.sm),
            Row(children: [Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: zoom)), const Spacer(), IconBtn(Ic.calendar, size: 32, iconSize: 16, tip: tr('Today', 'Hoy'), onTap: _goToday)]),
          ]);
        }
        return Row(children: [
          groups,
          const SizedBox(width: Sp.md),
          Expanded(child: made),
          zoom,
          const SizedBox(width: Sp.sm),
          Btn(tr('Today', 'Hoy'), icon: Ic.calendar, onTap: _goToday),
          const SizedBox(width: Sp.xs),
          simple,
        ]);
      }),
    );
  }

  Widget _leftRow(BuildContext context, _Row r, int i, Set<String> bad, DateTime today) {
    final hot = i == _hoverRow;
    if (r.kind == _Kind.group) {
      final open = !_collapsed.contains(r.key);
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hoverRow = i),
        onExit: (_) => setState(() => _hoverRow = -1),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => open ? _collapsed.add(r.key) : _collapsed.remove(r.key)),
          child: Container(
            color: hot ? C.hover : null,
            padding: EdgeInsets.only(left: pageSide(context), right: Sp.md),
            child: Row(children: [
              AnimatedRotation(turns: open ? .25 : 0, duration: Mo.base, curve: Mo.ease, child: Icon(Ic.chevronRight, size: 14, color: C.faint)),
              const SizedBox(width: 6),
              Expanded(child: Text(r.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w600))),
              Text('${r.count}', style: TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
        ),
      );
    }
    final t = r.task!;
    final late = t.isOpen && t.due != null && dateOnly(t.due!).isBefore(today);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoverRow = i),
      onExit: (_) => setState(() => _hoverRow = -1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openTask(context, t),
        onSecondaryTapUp: (d) => _menu(context, t, d.globalPosition),
        child: Container(
          color: hot ? C.hover : null,
          padding: EdgeInsets.only(left: pageSide(context) + 20, right: Sp.md),
          child: Row(children: [
            _StatusDot(color: r.color, progress: _progress(t), done: t.isDone, milestone: t.milestone),
            const SizedBox(width: Sp.sm + 2),
            Expanded(
              child: Row(children: [
                Flexible(
                  child: DefaultTextStyle.merge(style: TextStyle(fontSize: Fs.sm, color: t.isDone ? C.faint : C.text2), child: StrikeText(t.title, struck: t.isDone, maxLines: 1, color: C.faint)),
                ),
                if (bad.contains(t.id)) ...[
                  const SizedBox(width: 6),
                  Tooltip(message: tr('Starts before a task it depends on ends', 'Empieza antes de que acabe una tarea de la que depende'), child: Icon(Ic.triangleAlert, size: 13, color: _clash)),
                ],
              ]),
            ),
            const SizedBox(width: Sp.sm),
            if (t.priority != Priority.none) ...[PriorityMark(t.priority, size: 12, off: !t.isOpen), const SizedBox(width: 6)],
            if (t.due != null)
              Text(_d(t.due!), style: TextStyle(color: late ? C.late : C.faint, fontSize: Fs.xs, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
      ),
    );
  }

  Widget _ghost(DateTime first, int row) {
    final a = math.min(_newA!, _newB!), b = math.max(_newA!, _newB!);
    final n = b - a + 1;
    final l = a * _dw, w = n * _dw;
    final top = row * _rowH + (_rowH - _barH) / 2;
    final s = _plus(first, a), e = _plus(first, b);
    return Positioned(
      left: l,
      top: top - 26,
      width: math.max(w, 200),
      height: _barH + 26,
      child: IgnorePointer(
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: 0,
            top: 0,
            height: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(R.xs), boxShadow: kDepth),
              alignment: Alignment.center,
              child: Text(n == 1 ? _d(e) : tr('${_d(s)} → ${_d(e)} · $n days', '${_d(s)} → ${_d(e)} · $n días'),
                  style: TextStyle(fontSize: Fs.xxs, color: C.onPrimary, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
          Positioned(left: 0, top: 26, width: w, height: _barH, child: CustomPaint(painter: _DashedBox(C.text2))),
        ]),
      ),
    );
  }

  Widget _newRow(BuildContext context, DateTime today) => Hover(
        r: 0,
        onTap: () => _create(today, today),
        builder: (h) => Padding(
          padding: EdgeInsets.only(left: pageSide(context) + 20, right: Sp.md),
          child: Row(children: [
            Icon(Ic.plus, size: 14, color: h ? C.text : C.faint),
            const SizedBox(width: Sp.sm + 2),
            Text(tr('New task', 'Nueva tarea'), style: TextStyle(color: h ? C.text : C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500)),
          ]),
        ),
      );

  Widget _groupBar(List<Task> tasks, int row, DateTime first) {
    var a = dateOnly(tasks.first.begin!), b = dateOnly(tasks.first.due ?? tasks.first.begin!);
    var w = 0.0, done = 0.0;
    for (final t in tasks) {
      final (s, e) = _span(t);
      if (s.isBefore(a)) a = s;
      if (e.isAfter(b)) b = e;
      final n = _days(s, e) + 1.0;
      w += n;
      done += n * _progress(t);
    }
    final l = _days(first, a) * _dw;
    final width = (_days(a, b) + 1) * _dw;
    final p = w == 0 ? 0.0 : done / w;
    return Positioned(
      left: l,
      top: row * _rowH + _rowH / 2 - 2.5,
      width: width,
      height: 5,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(color: C.veil(.1), borderRadius: BorderRadius.circular(3)),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: p.clamp(0, 1),
              child: DecoratedBox(decoration: BoxDecoration(color: C.veil(.48), borderRadius: BorderRadius.circular(3))),
            ),
          ),
        ),
      ),
    );
  }

  Widget _undatedRow(Task t, int row, DateTime first, double w) {
    final hot = row == _hoverRow && _hoverX != null;
    final day = hot ? (_hoverX! / _dw).floor() : 0;
    return Positioned(
      left: 0,
      top: row * _rowH,
      width: w,
      height: _rowH,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final at = _plus(first, (d.localPosition.dx / _dw).floor());
            AppState.instance.update(t, (t) => t.due = at, label: tr('Schedule', 'Programar'));
            _say(tr('"${t.title}" scheduled on ${_d(at)}', '«${t.title}» programada el ${_d(at)}'));
          },
          child: Stack(children: [
            if (hot)
              Positioned(
                left: day * _dw,
                top: (_rowH - _barH) / 2,
                width: math.max(_dw, 14),
                height: _barH,
                child: CustomPaint(painter: _DashedBox(C.lineStrong)),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, Task t, int row, DateTime first, Color color, bool conflict, List<_Row> rows, Map<String, int> rowOf) {
    final r = _rect(t, row, first);
    final p = _progress(t);
    final hot = _hoverBar == t.id || _dragId == t.id;
    final dragging = _dragId == t.id;
    final (s, e) = _span(t);
    final days = _days(s, e) + 1;
    final label = t.title;
    final measured = _measured(t);
    final named = _barText(label);
    bool inside() => !t.milestone && r.width - (_h.hasClients ? math.max(0.0, _h.offset - r.left) : 0.0) - 34 >= math.min(named, 260);

    Widget body;
    if (t.milestone) {
      body = Center(
        child: Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: t.isDone ? color.withValues(alpha: .45) : (C.light ? C.ink(color) : Color.lerp(color, Colors.white, .22)),
              borderRadius: BorderRadius.circular(2),
              border: conflict ? Border.all(color: _clash, width: 1.4) : null,
            ),
          ),
        ),
      );
    } else {
      final paint = Paint2.of(color, hot: hot);
      final base = t.isDone ? (C.light ? C.s3 : C.s4) : paint.fill;
      final fill = t.isDone ? (C.light ? C.s6 : C.s5) : paint.ink.withValues(alpha: .14);
      body = AnimatedContainer(
        duration: Mo.fast,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(R.sm),
          border: conflict ? Border.all(color: _clash, width: 1.4) : null,
          boxShadow: dragging ? Sh.lifted : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(R.sm),
          child: Stack(children: [
            if (p > 0)
              Positioned(left: 0, top: 0, bottom: 0, width: r.width * p, child: ColoredBox(color: fill)),
            if (!t.milestone)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _h,
                  builder: (context, child) {
                    final hidden = _h.hasClients ? _h.offset - r.left : 0.0;
                    if (!inside()) return const SizedBox.shrink();
                    return Padding(padding: EdgeInsets.only(left: 9 + hidden.clamp(0.0, math.max(0.0, r.width - 18)), right: 9), child: child);
                  },
                  child: LayoutBuilder(builder: (_, box) => Row(children: [
                    Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: t.isDone ? C.ghost : paint.ink)),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.xs + .5, fontWeight: FontWeight.w600, color: t.isDone ? C.muted : paint.ink, height: 1.2)),
                    ),
                    if (measured && box.maxWidth >= _barText(label) + 56) Text('${(p * 100).round()} %', style: TextStyle(fontSize: Fs.xxs, color: t.isDone ? C.muted : paint.soft, fontFeatures: [FontFeature.tabularFigures()])),
                  ])),
                ),
              ),
            if (hot && !t.milestone) ...[
              Positioned(left: 2, top: 5, bottom: 5, width: 2.5, child: DecoratedBox(decoration: BoxDecoration(color: t.isDone ? C.muted : paint.soft, borderRadius: BorderRadius.circular(2)))),
              Positioned(right: 2, top: 5, bottom: 5, width: 2.5, child: DecoratedBox(decoration: BoxDecoration(color: t.isDone ? C.muted : paint.soft, borderRadius: BorderRadius.circular(2)))),
            ],
          ]),
        ),
      );
    }

    final outside = Positioned(
            left: r.right + Sp.lg,
            top: r.top,
            height: _barH,
            child: AnimatedBuilder(
              animation: _h,
              builder: (_, child) => Visibility(visible: !inside() && (!_h.hasClients || r.right + Sp.lg >= _h.offset), child: child!),
              child: IgnorePointer(
              child: Center(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: label, style: TextStyle(color: t.isDone ? C.muted : C.text2, fontWeight: FontWeight.w600)),
                    TextSpan(text: '  ${_d(e)}', style: TextStyle(color: C.faint)),
                  ]),
                  style: const TextStyle(fontSize: Fs.xs),
                ),
              ),
              ),
            ),
          );

    Widget edge(String mode) => MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => setState(() {
              _dragId = t.id;
              _dragMode = mode;
              _dragPx = 0;
              _message = null;
            }),
            onHorizontalDragUpdate: (d) => setState(() => _dragPx += d.delta.dx),
            onHorizontalDragEnd: (_) => _endDrag(t),
          ),
        );

    final pill = dragging
        ? Positioned(
            left: r.left + r.width / 2 - 90,
            width: 180,
            top: r.top - 26,
            height: 20,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  height: 20,
                  decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(R.xs), boxShadow: kDepth),
                  alignment: Alignment.center,
                  child: Text(
                    t.milestone || days == 1 ? _d(e) : tr('${_d(s)} → ${_d(e)} · $days days', '${_d(s)} → ${_d(e)} · $days días'),
                    style: TextStyle(fontSize: Fs.xxs, color: C.onPrimary, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
              ),
            ),
          )
        : null;

    return Positioned.fill(
      child: Stack(clipBehavior: Clip.none, children: [
        outside,
        Positioned.fromRect(
          rect: r,
          child: MouseRegion(
            onEnter: (_) => setState(() => _hoverBar = t.id),
            onExit: (_) => setState(() => _hoverBar = _hoverBar == t.id ? null : _hoverBar),
            cursor: dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => openTask(context, t),
              onSecondaryTapUp: (d) => _menu(context, t, d.globalPosition),
              onHorizontalDragStart: (_) => setState(() {
                _dragId = t.id;
                _dragMode = 'move';
                _dragPx = 0;
                _message = null;
              }),
              onHorizontalDragUpdate: (d) => setState(() => _dragPx += d.delta.dx),
              onHorizontalDragEnd: (_) => _endDrag(t),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(child: TaskSpot(id: t.id, child: body)),
                if (!t.milestone) ...[
                  Positioned(left: -2, top: 0, bottom: 0, width: 8, child: edge('start')),
                  Positioned(right: -2, top: 0, bottom: 0, width: 8, child: edge('end')),
                ],
              ]),
            ),
          ),
        ),
        if ((hot && _dragId == null) || _linkFrom == t.id)
          Positioned(
            left: r.right + (t.milestone ? 2 : 3),
            top: r.center.dy - 6,
            width: 12,
            height: 12,
            child: MouseRegion(
              cursor: SystemMouseCursors.precise,
              onEnter: (_) => setState(() => _hoverBar = t.id),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanStart: (d) => setState(() {
                  _linkFrom = t.id;
                  _linkAt = r.centerRight + const Offset(9, 0) + d.localPosition - const Offset(6, 6);
                }),
                onPanUpdate: (d) => setState(() => _linkAt = (_linkAt ?? r.centerRight) + d.delta),
                onPanEnd: (_) {
                  final at = _linkAt;
                  Task? to;
                  if (at != null) {
                    final i = (at.dy / _rowH).floor();
                    if (i >= 0 && i < rows.length && rows[i].task?.begin != null) {
                      final c = rows[i].task!;
                      if (_rect(c, i, first).inflate(6).contains(at)) to = c;
                    }
                  }
                  setState(() {
                    _linkFrom = null;
                    _linkAt = null;
                  });
                  if (to != null) _link(t, to);
                },
                child: Center(
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: C.s2, border: Border.all(color: C.text2, width: 1.4)),
                  ),
                ),
              ),
            ),
          ),
        ?pill,
      ]),
    );
  }

  Widget _statusBar(String text, bool bad, double leftW) {
    return LayoutBuilder(builder: (context, c) {
    final narrow = c.maxWidth < 760;
    return Container(
      height: 40,
      padding: EdgeInsets.fromLTRB(MediaQuery.sizeOf(context).width < 600 ? M.side : leftW + Sp.lg, 0, Sp.sm, 0),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: C.lineSoft))),
      child: Row(children: [
        if (bad) ...[Icon(Ic.triangleAlert, size: 14, color: _clash), const SizedBox(width: Sp.sm)],
        Expanded(
          child: AnimatedSwitcher(
            duration: Mo.fast,
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
            child: Text(text,
                key: ValueKey(text),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: bad ? _clash : C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ),
        if (narrow) ...[
          IconBtn(Ic.undo2, tip: tr('Undo', 'Deshacer'), onTap: _canUndo ? _undo : null),
          IconBtn(Ic.rotateCcw, tip: tr('Reset', 'Restablecer'), onTap: _canUndo ? _reset : null),
        ] else ...[
          Btn(tr('Undo', 'Deshacer'), icon: Ic.undo2, dense: true, ghost: true, onTap: _canUndo ? _undo : null),
          Btn(tr('Reset', 'Restablecer'), icon: Ic.rotateCcw, dense: true, ghost: true, onTap: _canUndo ? _reset : null),
        ],
      ]),
    );
    });
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, required this.progress, required this.done, required this.milestone});
  final Color color;
  final double progress;
  final bool done;
  final bool milestone;

  @override
  Widget build(BuildContext context) => SizedBox(width: 14, height: 14, child: CustomPaint(painter: _DotPainter(color, progress, done, milestone)));
}

class _DotPainter extends CustomPainter {
  _DotPainter(this.color, this.progress, this.done, this.milestone);
  final Color color;
  final double progress;
  final bool done, milestone;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    if (milestone) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(math.pi / 4);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 8, height: 8), const Radius.circular(1.5));
      canvas.drawRRect(r, Paint()..color = done ? color.withValues(alpha: .5) : color);
      canvas.restore();
      return;
    }
    const r = 5.5;
    if (done) {
      canvas.drawCircle(c, r, Paint()..color = C.dim);
      final p = Path()
        ..moveTo(c.dx - 2.4, c.dy + .1)
        ..lineTo(c.dx - .6, c.dy + 1.9)
        ..lineTo(c.dx + 2.6, c.dy - 1.6);
      canvas.drawPath(
          p,
          Paint()
            ..color = C.s2
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      return;
    }
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = color.withValues(alpha: .85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
    if (progress > 0) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r - 2.2), -math.pi / 2, math.pi * 2 * progress, true, Paint()..color = color.withValues(alpha: .85));
    }
  }

  @override
  bool shouldRepaint(_DotPainter o) => o.color != color || o.progress != progress || o.done != done || o.milestone != milestone;
}

const _phaseColors = [0xFFB48CB9, 0xFF6FAE9C, 0xFF7F9DB8, 0xFFC29A5B, 0xFFC98395, 0xFFA3A39A];
Color _phase(int i) => Color(_phaseColors[i % _phaseColors.length]);

Color _soft(Color c) {
  final g = (c.r * .299 + c.g * .587 + c.b * .114);
  return Color.from(alpha: 1, red: c.r + (g - c.r) * .35, green: c.g + (g - c.g) * .35, blue: c.b + (g - c.b) * .35);
}

double _barText(String s) => (TextPainter(text: TextSpan(text: s, style: TextStyle(fontFamily: appFont, fontSize: Fs.xs + .5, fontWeight: FontWeight.w600)), maxLines: 1, textDirection: TextDirection.ltr)..layout()).width;

Color get _clash => C.light ? C.rose : const Color(0xFFE8708F);

int _days(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

class _HeadPainter extends CustomPainter {
  _HeadPainter(this.first, this.days, this.dw, this.today, this.zoom, this.scroll) : super(repaint: scroll);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final String zoom;
  final ScrollController scroll;

  void _text(Canvas canvas, String s, Offset at, {Color? color, FontWeight w = FontWeight.w500, double size = Fs.xs, bool center = false}) { color ??= C.faint;
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontFamily: appFont, color: color, fontSize: size, fontWeight: w, fontFeatures: const [FontFeature.tabularFigures()])),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center ? at - Offset(tp.width / 2, 0) : at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final month = zoom == 'month';
    final off = scroll.hasClients ? scroll.offset : 0.0;
    final spans = <(double, double, String)>[];
    var i = 0;
    while (i < days) {
      final d = _plus(first, i);
      final DateTime next;
      final String label;
      if (month) {
        final q = (d.month - 1) ~/ 3;
        next = DateTime(d.year, q * 3 + 4, 1);
        label = tr('Q${q + 1} ${d.year}', 'T${q + 1} ${d.year}');
      } else {
        next = DateTime(d.year, d.month + 1, 1);
        label = _cap(DateFormat(d.month == 1 || spans.isEmpty ? 'MMMM y' : 'MMMM', Lang.code).format(d));
      }
      final j = math.max(i + 1, math.min(days, _days(first, next)));
      spans.add((i * dw, j * dw, label));
      i = j;
    }
    for (final (a, b, label) in spans) {
      if (b < off || a > off + size.width) continue;
      final tp = TextPainter(
        text: TextSpan(text: label, style: TextStyle(fontFamily: appFont, color: C.text2, fontSize: Fs.xs, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr,
      )..layout();
      final x = math.min(math.min(math.max(a, off) + 8, b - tp.width - 8), off + size.width - tp.width - 8);
      if (x < a) continue;
      tp.paint(canvas, Offset(x, 8));
    }
    if (month) {
      for (var k = 0; k < days; k++) {
        final d = _plus(first, k);
        if (d.day == 1) _text(canvas, _cap(DateFormat('MMM', Lang.code).format(d).replaceAll('.', '')), Offset(k * dw + 6, 30));
      }
    }
    if (!month) {
      for (var i = 0; i < days; i++) {
        final d = _plus(first, i);
        if (d == today) continue;
        final show = zoom == 'day' || d.weekday == 1;
        if (!show) continue;
        _text(canvas, '${d.day}', Offset(i * dw + (zoom == 'day' ? dw / 2 : 0), 30), color: d.weekday > 5 ? C.dim : C.faint, center: zoom == 'day');
      }
    }
    final tx = _days(first, today) * dw + dw / 2;
    final tp = TextPainter(
      text: TextSpan(text: tr('Today', 'Hoy'), style: TextStyle(fontFamily: appFont, color: C.onPrimary, fontSize: Fs.xxs, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    final pill = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(tx, 37), width: tp.width + 14, height: 18), const Radius.circular(9));
    canvas.drawRRect(pill, Paint()..color = C.primary);
    tp.paint(canvas, Offset(tx - tp.width / 2, 37 - tp.height / 2));
  }

  @override
  bool shouldRepaint(_HeadPainter o) => o.scroll != scroll || o.first != first || o.dw != dw || o.days != days || o.zoom != zoom || o.today != today;
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.first, this.days, this.dw, this.today, this.zoom, this.hoverRow, this.rows);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final String zoom;
  final int hoverRow, rows;

  @override
  void paint(Canvas canvas, Size size) {
    final weekend = Paint()..color = C.veil(.024);
    final dot = Paint()..color = C.dim.withValues(alpha: .45);
    for (var i = 0; i < days; i++) {
      final d = _plus(first, i);
      final x = i * dw;
      if (zoom != 'month' && d.weekday > 5) canvas.drawRect(Rect.fromLTWH(x, 0, dw, size.height), weekend);
      final mark = zoom == 'day' ? d.weekday == 1 : (zoom == 'week' ? d.weekday == 1 : d.day == 1);
      if (mark) {
        for (var y = 4.0; y < size.height; y += 8) {
          canvas.drawCircle(Offset(x, y), .9, dot);
        }
      }
    }
    if (hoverRow >= 0 && hoverRow < rows) canvas.drawRect(Rect.fromLTWH(0, hoverRow * _rowH, size.width, _rowH), Paint()..color = C.hover);
    final tx = _days(first, today) * dw + dw / 2;
    canvas.drawLine(
        Offset(tx, 0),
        Offset(tx, size.height),
        Paint()
          ..color = C.text.withValues(alpha: .5)
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_GridPainter o) => o.first != first || o.dw != dw || o.days != days || o.zoom != zoom || o.hoverRow != hoverRow || o.rows != rows;
}

class _Link {
  _Link(this.from, this.to, this.bad, this.hot);
  final Rect from, to;
  final bool bad, hot;
}

class _LinkPainter extends CustomPainter {
  _LinkPainter(this.links);
  final List<_Link> links;

  @override
  void paint(Canvas canvas, Size size) {
    final sorted = [...links]..sort((a, b) => (a.bad ? 2 : (a.hot ? 1 : 0)).compareTo(b.bad ? 2 : (b.hot ? 1 : 0)));
    for (final l in sorted) {
      final color = l.bad ? _clash : (l.hot ? C.text2.withValues(alpha: .8) : C.veil(.24));
      final p = Paint()
        ..color = color
        ..strokeWidth = l.bad || l.hot ? 1.3 : 1
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      final a = l.from.centerRight;
      final b = l.to.centerLeft;
      final pts = <Offset>[a];
      const out = 8.0;
      if (b.dx - 6 >= a.dx + out) {
        final mx = a.dx + out;
        pts.addAll([Offset(mx, a.dy), Offset(mx, b.dy), b]);
      } else {
        final gapY = b.dy > a.dy ? l.to.top - (_rowH - _barH) / 2 : l.to.bottom + (_rowH - _barH) / 2;
        pts.addAll([Offset(a.dx + out, a.dy), Offset(a.dx + out, gapY), Offset(b.dx - out - 2, gapY), Offset(b.dx - out - 2, b.dy), b]);
      }
      canvas.drawPath(_rounded(pts, 4), p);
      final tip = Path()
        ..moveTo(b.dx, b.dy)
        ..lineTo(b.dx - 5, b.dy - 3.5)
        ..lineTo(b.dx - 5, b.dy + 3.5)
        ..close();
      canvas.drawPath(tip, Paint()..color = color);
    }
  }

  static Path _rounded(List<Offset> pts, double radius) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length - 1; i++) {
      final p0 = pts[i - 1], p1 = pts[i], p2 = pts[i + 1];
      final d1 = (p1 - p0).distance, d2 = (p2 - p1).distance;
      final r = math.min(radius, math.min(d1, d2) / 2);
      if (r <= .5) {
        path.lineTo(p1.dx, p1.dy);
        continue;
      }
      final a = p1 - (p1 - p0) / d1 * r;
      final b = p1 + (p2 - p1) / d2 * r;
      path.lineTo(a.dx, a.dy);
      path.quadraticBezierTo(p1.dx, p1.dy, b.dx, b.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
    return path;
  }

  @override
  bool shouldRepaint(_LinkPainter o) => true;
}

class _DraftLink extends CustomPainter {
  _DraftLink(this.a, this.b);
  final Offset a, b;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = C.text2
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    final mx = (a.dx + b.dx) / 2;
    canvas.drawPath(Path()..moveTo(a.dx, a.dy)..cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy), p);
    canvas.drawCircle(b, 3, Paint()..color = C.text2);
  }

  @override
  bool shouldRepaint(_DraftLink o) => o.a != a || o.b != b;
}

class _DashedBox extends CustomPainter {
  _DashedBox(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(R.xs)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3), p);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox o) => o.color != color;
}
