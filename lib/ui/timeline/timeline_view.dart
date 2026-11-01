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
import '../tasks/task_detail.dart';

class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.tasks, this.sections = const []});
  final List<Task> tasks;

  final List<Section> sections;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

const _rowH = 32.0;
const _headH = 52.0;
const _barH = 22.0;
const _labels = {'move': 'Mover en el cronograma', 'start': 'Cambiar inicio', 'end': 'Cambiar fin', 'link': 'Unir tareas'};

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
    _settle.addListener(() => setState(() => _dragPx = lerpDouble(_settleFrom, _settleTo, Curves.easeOut.transform(_settle.value))!));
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

  double get _dw => lerpDouble(_zoomFrom, _zoomTo, Curves.easeInOutCubic.transform(_zoomAnim.isAnimating ? _zoomAnim.value : 1))!;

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
    _say(t.milestone || days == 1 ? '«${t.title}»: ${_d(e)}' : '«${t.title}»: ${_d(s)} → ${_d(e)} · $days días');
  }

  void _endDrag(Task t) {
    final target = (_dragPx / _dw).round() * _dw;
    _settleFrom = _dragPx;
    _settleTo = target;
    _settle.forward(from: 0).whenComplete(() => _commit(t));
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
    _say('Deshecho: ${label!.toLowerCase()}');
  }

  void _reset() {
    var n = 0;
    while (_canUndo) {
      AppState.instance.undo();
      _made--;
      n++;
    }
    _made = 0;
    if (n > 0) _say(n == 1 ? 'Cronograma como estaba (1 cambio deshecho)' : 'Cronograma como estaba ($n cambios deshechos)');
  }

  void _link(Task from, Task to) {
    if (from.id == to.id || to.dependsOn.contains(from.id) || _reaches(from, to.id)) {
      _say('No se pueden unir: se formaría un círculo', bad: true);
      return;
    }
    AppState.instance.update(to, (t) => t.dependsOn.add(from.id), label: _labels['link']!);
    _made++;
    _say('«${to.title}» depende ahora de «${from.title}»');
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
      const MenuOpt('open', 'Abrir', icon: Ic.squarePen),
      MenuOpt('done', t.isDone ? 'Reabrir' : 'Completar', icon: Ic.circleCheck),
      MenuOpt('milestone', t.milestone ? 'Quitar hito' : 'Convertir en hito', icon: Ic.flag, divider: true),
      if (t.dependsOn.isNotEmpty) MenuOpt('unlink', t.dependsOn.length == 1 ? 'Quitar la dependencia' : 'Quitar ${t.dependsOn.length} dependencias', icon: Ic.link),
    ]);
    if (!context.mounted || v == null) return;
    switch (v) {
      case 'open':
        openTask(context, t);
      case 'done':
        s.toggle(t);
      case 'milestone':
        s.update(t, (t) {
          t.milestone = !t.milestone;
          if (t.milestone) t.start = null;
        }, label: t.milestone ? 'Quitar hito' : 'Convertir en hito');
      case 'unlink':
        s.update(t, (t) => t.dependsOn.clear(), label: 'Quitar dependencias');
    }
  }

  static String _d(DateTime d) => DateFormat('d MMM', 'es').format(d).replaceAll('.', '');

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
        if (t.isOpen) undated.add(t);
        continue;
      }
      String key;
      if (group == 'section') {
        key = secIds.contains(t.sectionId) ? t.sectionId! : '_none';
        names[key] = key == '_none' ? 'Sin sección' : widget.sections.firstWhere((x) => x.id == key).name;
        final i = widget.sections.indexWhere((x) => x.id == key);
        colors[key] = i <= 0 ? s.colorOf(t) : _phase(s.colorOf(t), i);
      } else if (group == 'list') {
        final l = s.listOf(t);
        key = l?.id ?? '_inbox';
        names[key] = l?.name ?? 'Bandeja';
        colors[key] = s.colorOf(t);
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
          rows.add(_Row.task(t, k, group == 'section' ? colors[k]! : s.colorOf(t)));
        }
      }
    }
    if (undated.isNotEmpty) {
      rows.add(_Row.group('_undated', 'Sin fecha', C.faint, undated.length));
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
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToday());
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
        const Expanded(child: EmptyState(icon: Ic.timeline, title: 'Nada que mostrar', subtitle: 'Las tareas con fecha aparecen aquí como barras')),
      ]);
    }

    String hint;
    var hintBad = false;
    if (live != null) {
      hint = '«${live.$2.title}» empieza antes de que acabe «${live.$1.title}»';
      hintBad = true;
    } else if (_dragId != null) {
      final t = byId[_dragId]!;
      final (a, b) = _span(t);
      final n = _days(a, b) + 1;
      hint = t.milestone || n == 1 ? '«${t.title}»: ${_d(b)}' : '«${t.title}»: ${_d(a)} → ${_d(b)} · $n días';
    } else if (_linkFrom != null) {
      hint = 'Suelta sobre otra tarea para que dependa de «${byId[_linkFrom]?.title ?? ''}»';
    } else if (_message != null) {
      hint = _message!;
      hintBad = _messageBad;
    } else if (conflicts.isNotEmpty) {
      final (p, t) = conflicts.first;
      hint = conflicts.length == 1 ? '«${t.title}» empieza antes de que acabe «${p.title}»' : '${conflicts.length} tareas empiezan antes de que acabe la anterior';
      hintBad = true;
    } else {
      hint = 'Arrastra una barra para moverla, sus bordes para cambiar las fechas o su punto final para unirla a otra';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _toolbar(context, done.length, pct, group, canSection),
      SizedBox(
        height: _headH,
        child: Row(children: [
          SizedBox(
            width: leftW,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.md, 8),
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Text('${all.where((t) => t.begin != null || t.isOpen).length} tareas',
                    style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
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
      const Divider(height: 1, thickness: 1, color: C.lineSoft),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: leftW,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
              child: ListView.builder(
                controller: _left,
                itemCount: rows.length,
                itemExtent: _rowH,
                itemBuilder: (context, i) => _leftRow(context, rows[i], i, bad, today),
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
                          height: canvasH,
                          child: Stack(clipBehavior: Clip.none, children: [
                            Positioned.fill(child: CustomPaint(painter: _GridPainter(first, days, dw, today, _zoomKey, _hoverRow, rows.length))),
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
                        const SizedBox(width: 8),
                      ]),
                    ),
                  ),
                  ),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _h,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: days * _dw,
                  height: rows.length * _rowH,
                  child: Stack(children: [
                    Positioned.fill(child: CustomPaint(painter: _GridPainter(first, days, _dw, today, rows.length, tq.line, C.amber))),
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _DepPainter([
                          for (final t in rows)
                            for (final d in t.dependsOn)
                              if (index[d] != null && rows[index[d]!].due != null && t.begin != null)
                                (
                                  Offset(xOf(rows[index[d]!].due!) + _dw, index[d]! * _rowH + _rowH / 2),
                                  Offset(xOf(t.begin!), index[t.id]! * _rowH + _rowH / 2),
                                ),
                        ], tq.muted),
                      ),
                    ),
                    for (var i = 0; i < rows.length; i++)
                      if (rows[i].begin == null)
                        Positioned(
                          left: 0,
                          top: i * _rowH,
                          width: days * _dw,
                          height: _rowH,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              final day = first.add(Duration(days: (d.localPosition.dx / _dw).floor()));
                              AppState.instance.update(rows[i], (t) => t.due = day, label: 'Programar');
                            },
                            child: Center(child: Text('Toca un día para programarla', style: const TextStyle(color: C.faint, fontSize: Fs.xs))),
                          ),
                        )
                      else
                        _Bar(
                          key: ValueKey(rows[i].id),
                          task: rows[i],
                          top: i * _rowH,
                          left: xOf(rows[i].begin!),
                          width: ((rows[i].due ?? rows[i].begin!).difference(dateOnly(rows[i].begin!)).inDays + 1).clamp(1, 3650) * _dw,
                          dw: _dw,
                          color: AppState.instance.colorOf(rows[i]),
                        ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Bar extends StatefulWidget {
  const _Bar({super.key, required this.task, required this.top, required this.left, required this.width, required this.dw, required this.color});
  final Task task;
  final double top, left, width, dw;
  final Color color;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  double _dx = 0;
  double _dl = 0;
  double _dr = 0;

  void _commit({int move = 0, int startShift = 0, int endShift = 0}) {
    final s = AppState.instance;
    final t = widget.task;
    if (move == 0 && startShift == 0 && endShift == 0) return;
    s.update(t, (t) {
      final b = t.begin!;
      var start = DateTime(b.year, b.month, b.day + move + startShift, b.hour, b.minute);
      final e = t.due ?? b;
      var end = DateTime(e.year, e.month, e.day + move + endShift, e.hour, e.minute);
      if (dateOnly(end).isBefore(dateOnly(start))) end = DateTime(start.year, start.month, start.day, e.hour, e.minute);
      if (startShift != 0 && dateOnly(start).isAfter(dateOnly(end))) start = end;
      t.due = end;
      t.start = dateOnly(start) == dateOnly(end) ? null : dateOnly(start);
    }, label: 'Mover en la línea de tiempo');
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final left = widget.left + _dx + _dl;
    final width = (widget.width - _dl + _dr).clamp(widget.dw * .6, 1e6);
    const handle = 8.0;
    return Positioned(
      top: widget.top + 6,
      left: left,
      width: width,
      height: _rowH - 12,
      child: GestureDetector(
        onTap: () => openTask(context, t),
        onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
        onHorizontalDragEnd: (_) {
          final n = (_dx / widget.dw).round();
          setState(() => _dx = 0);
          _commit(move: n);
        },
        child: Tooltip(
          message: '${t.title}\n${t.begin == null ? '' : DateFormat('d MMM', 'es').format(t.begin!)} - ${t.due == null ? '' : DateFormat('d MMM', 'es').format(t.due!)}',
          waitDuration: const Duration(milliseconds: 600),
          child: Container(
            decoration: BoxDecoration(
              color: t.isOpen ? C.s4 : C.s2,
              borderRadius: BorderRadius.circular(R.xs),
              border: Border.all(color: C.line),
            ),
            child: Stack(children: [
              Positioned.fill(
                left: handle,
                right: handle,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Row(children: [
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: t.isOpen ? C.text : C.faint, decoration: t.isOpen ? null : TextDecoration.lineThrough, decorationColor: C.faint)),
                    ),
                  ]),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(() => _dl += d.delta.dx),
                    onHorizontalDragEnd: (_) {
                      final n = (_dl / widget.dw).round();
                      setState(() => _dl = 0);
                      _commit(startShift: n);
                    },
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: GestureDetector(
                    onHorizontalDragUpdate: (d) => setState(() => _dr += d.delta.dx),
                    onHorizontalDragEnd: (_) {
                      final n = (_dr / widget.dw).round();
                      setState(() => _dr = 0);
                      _commit(endShift: n);
                    },
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _HeadPainter extends CustomPainter {
  _HeadPainter(this.first, this.days, this.dw, this.today, this.muted, this.text, this.accent);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final Color muted, text, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final month = DateFormat('MMM y', 'es');
    final step = dw < 24 ? 7 : 1;
    for (var i = 0; i < days; i++) {
      final d = first.add(Duration(days: i));
      final x = i * dw;
      if (d.day == 1 || i == 0) {
        final tp = TextPainter(text: TextSpan(text: month.format(d), style: TextStyle(color: text, fontSize: Fs.xs, fontWeight: FontWeight.w500)), textDirection: TextDirection.ltr)
          ..layout();
        tp.paint(canvas, Offset(x + 4, 4));
      }
      if (i % step != 0 && d != today) continue;
      final isToday = d == today;
      final tp = TextPainter(
        text: TextSpan(
          text: '${d.day}',
          style: TextStyle(color: isToday ? accent : (d.weekday > 5 ? muted.withValues(alpha: .75) : muted), fontSize: Fs.xs, fontWeight: isToday ? FontWeight.w600 : FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + (dw - tp.width) / 2, 24));
    }
  }

  @override
  bool shouldRepaint(_HeadPainter o) => o.first != first || o.dw != dw || o.days != days;
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.first, this.days, this.dw, this.today, this.rows, this.line, this.accent);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final int rows;
  final Color line, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = line;
    final weekend = Paint()..color = line.withValues(alpha: line.a * .5);
    for (var i = 0; i < days; i++) {
      final d = first.add(Duration(days: i));
      if (d.weekday > 5) canvas.drawRect(Rect.fromLTWH(i * dw, 0, dw, size.height), weekend);
      if (d.weekday == 1 || dw >= 30) canvas.drawLine(Offset(i * dw, 0), Offset(i * dw, size.height), p);
    }
    for (var r = 1; r <= rows; r++) {
      canvas.drawLine(Offset(0, r * _rowH), Offset(size.width, r * _rowH), p);
    }
    final tx = today.difference(first).inDays * dw + dw / 2;
    canvas.drawLine(Offset(tx, 0), Offset(tx, size.height), Paint()
      ..color = accent
      ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_GridPainter o) => o.first != first || o.dw != dw || o.rows != rows || o.days != days;
}

class _DepPainter extends CustomPainter {
  _DepPainter(this.links, this.color);
  final List<(Offset, Offset)> links;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    for (final (a, b) in links) {
      final midX = a.dx + 10;
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(midX, a.dy)
        ..lineTo(midX, b.dy)
        ..lineTo(b.dx - 2, b.dy);
      canvas.drawPath(path, p);
      canvas.drawPath(
        Path()
          ..moveTo(b.dx - 2, b.dy)
          ..lineTo(b.dx - 8, b.dy - 4)
          ..lineTo(b.dx - 8, b.dy + 4)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_DepPainter o) => true;
}
