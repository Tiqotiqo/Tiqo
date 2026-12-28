import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../mobile/m_kit.dart';
import '../../mobile/m_sheet.dart';
import '../common.dart';
import '../kit.dart';
import '../tasks/task_detail.dart';
import '../tasks/task_fx.dart' show TaskSpot;
import '../../app/lang.dart';
import '../../app/theme.dart' show appFont;
import '../../app/nav.dart';
import '../../mobile/m_quick.dart';

const _headH = 58.0;
const _rowH = 42.0;
const _groupH = 44.0;
const _barH = 30.0;
const _label = TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, letterSpacing: -.1);

double _textW(String s) => (TextPainter(text: TextSpan(text: s, style: _label), maxLines: 1, textDirection: TextDirection.ltr)..layout()).width;
List<Color> get _vivid => [C.blue, C.sand, C.green, C.violet, C.rose, C.teal, C.amber];

Color _live(Color c, String seed) {
  final mx = math.max(c.r, math.max(c.g, c.b)), mn = math.min(c.r, math.min(c.g, c.b));
  return mx - mn < .12 ? _vivid[seed.hashCode.abs() % _vivid.length] : c;
}

const _scales = {'week': 46.0, 'month': 18.0, 'quarter': 7.0};

int _days(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
DateTime _plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
String _d(DateTime d) => DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', '');

class _Line {
  _Line.group(this.key, this.label, this.color, this.count, this.done) : task = null;
  _Line.task(this.task, this.color)
      : key = task!.id,
        label = task.title,
        count = 0,
        done = 0;
  final String key;
  final String label;
  final Color color;
  final Task? task;
  final int count;
  final int done;
  double get h => task == null ? _groupH : _rowH;
}

class TimelinePhone extends StatefulWidget {
  const TimelinePhone({super.key, required this.tasks, this.sections = const []});
  final List<Task> tasks;
  final List<Section> sections;

  @override
  State<TimelinePhone> createState() => _TimelinePhoneState();
}

class _TimelinePhoneState extends State<TimelinePhone> {
  final _h = ScrollController();
  final _v = ScrollController();
  final _collapsed = <String>{};
  double _dw = _scales['week']!;
  DateTime _first = DateTime.now();
  bool _jumped = false;
  String? _dragId;
  double _dragPx = 0;
  String _dragMode = 'move';

  String? _held;
  final _pointers = <int, Offset>{};
  double? _pinch0;
  double _dw0 = 0;

  @override
  void initState() {
    super.initState();
    _dw = AppState.instance.setting<double>('timelinePhoneDw', _scales['week']!);
  }

  @override
  void dispose() {
    _h.dispose();
    _v.dispose();
    super.dispose();
  }

  void _goToday({bool animate = true}) {
    if (!_h.hasClients || !_h.position.hasViewportDimension) return;
    final w = _h.position.viewportDimension;
    final x = (_days(_first, DateTime.now()) * _dw - w * .3).clamp(0.0, _h.position.maxScrollExtent);
    animate ? _h.animateTo(x, duration: const Duration(milliseconds: 420), curve: Mo.enter) : _h.jumpTo(x);
  }

  void _setScale(double dw, {double? focusX}) {
    dw = dw.clamp(5.0, 90.0);
    if (!_h.hasClients || !_h.position.hasViewportDimension) return setState(() => _dw = dw);
    final fx = focusX ?? _h.position.viewportDimension * .5;
    final day = (_h.offset + fx) / _dw;
    setState(() => _dw = dw);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_h.hasClients) _h.jumpTo((day * dw - fx).clamp(0.0, _h.position.maxScrollExtent));
    });
  }

  void _saveScale() => AppState.instance.setSetting('timelinePhoneDw', _dw);

  double _progress(Task t) {
    if (t.isDone) return 1;
    if (t.checklist.isNotEmpty) return t.checklist.where((c) => c.done).length / t.checklist.length;
    final subs = AppState.instance.subtasksOf(t.id);
    if (subs.isNotEmpty) return subs.where((x) => x.isDone).length / subs.length;
    return 0;
  }

  int _shift(Task t) {
    final n = (_dragPx / _dw).round();
    final len = _days(t.begin!, t.due ?? t.begin!);
    return switch (_dragMode) { 'start' => math.min(n, len), 'end' => math.max(n, -len), _ => n };
  }

  void _commit(Task t) {
    final n = _shift(t), mode = _dragMode;
    setState(() {
      _dragId = null;
      _dragPx = 0;
      _dragMode = 'move';
    });
    if (n == 0) return;
    AppState.instance.update(t, (t) {
      final b = t.begin!;
      final e = t.due ?? b;
      final start = DateTime(b.year, b.month, b.day + (mode == 'end' ? 0 : n));
      final end = DateTime(e.year, e.month, e.day + (mode == 'start' ? 0 : n), e.hour, e.minute);
      t.due = end;
      t.start = t.milestone || dateOnly(start) == dateOnly(end) ? null : start;
    }, label: mode == 'move' ? tr('Move in the timeline', 'Mover en el cronograma') : tr('Stretch in the timeline', 'Estirar en el cronograma'));
    HapticFeedback.selectionClick();
  }

  void _pull(Task t, double dx) {
    final was = _shift(t);
    setState(() => _dragPx = dx);
    if (_shift(t) != was) HapticFeedback.selectionClick();
  }

  Future<void> _groupMenu() async {
    final s = AppState.instance;
    final canSection = widget.sections.isNotEmpty;
    final cur = s.setting<String>('timelineGroup', canSection ? 'section' : 'list');
    final v = await showMActions<String>(context, [
      if (canSection) MAction('section', tr('By section', 'Por sección'), icon: Ic.layers, selected: cur == 'section'),
      MAction('list', tr('By list', 'Por lista'), icon: Ic.list, selected: cur == 'list'),
      MAction('none', tr('All together', 'Todo junto'), icon: Ic.timeline, selected: cur == 'none'),
    ], title: tr('Group', 'Agrupar'));
    if (v != null) s.setSetting('timelineGroup', v);
  }

  List<_Line> _lines(AppState s, List<Task> all) {
    final canSection = widget.sections.isNotEmpty;
    var group = s.setting<String>('timelineGroup', canSection ? 'section' : 'list');
    if (group == 'section' && !canSection) group = 'list';
    final secIds = {for (final x in widget.sections) x.id};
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
        colors[key] = _live(s.colorOf(t), key);
      } else if (group == 'list') {
        final l = s.listOf(t);
        key = l?.id ?? '_inbox';
        names[key] = l?.name ?? tr('Inbox', 'Bandeja');
        colors[key] = _live(s.colorOf(t), key);
      } else {
        key = '_all';
      }
      (groups[key] ??= []).add(t);
    }
    final order = groups.keys.toList()
      ..sort((a, b) {
        DateTime m(String k) => groups[k]!.map((t) => t.begin!).reduce((x, y) => x.isBefore(y) ? x : y);
        return m(a).compareTo(m(b));
      });
    final out = <_Line>[];
    for (final k in order) {
      final list = groups[k]!..sort((a, b) => a.begin!.compareTo(b.begin!));
      if (group != 'none') out.add(_Line.group(k, names[k] ?? '', colors[k] ?? C.muted, list.length, list.where((t) => t.isDone).length));
      if (!_collapsed.contains(k)) {
        for (final t in list) {
          out.add(_Line.task(t, group == 'none' ? _live(s.colorOf(t), t.id) : (colors[k] ?? _live(s.colorOf(t), t.id))));
        }
      }
    }
    if (undated.isNotEmpty) {
      out.add(_Line.group('_undated', tr('No date', 'Sin fecha'), C.faint, undated.length, 0));
      if (!_collapsed.contains('_undated')) {
        for (final t in undated) {
          out.add(_Line.task(t, s.colorOf(t)));
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final all = widget.tasks.where((t) => !t.isNote && (t.parentId == null || t.begin != null)).toList();
    final lines = _lines(s, all);

    var first = _plus(today, -45);
    var last = _plus(today, 150);
    for (final t in all) {
      final b = t.begin, e = t.due;
      if (b != null && dateOnly(b).isBefore(_plus(first, 14))) first = _plus(dateOnly(b), -21);
      if (e != null && dateOnly(e).isAfter(_plus(last, -30))) last = _plus(dateOnly(e), 45);
    }
    first = _plus(first, -(first.weekday - 1));
    _first = first;
    final days = _days(first, last) + 1;
    final canvasW = days * _dw;
    if (!_jumped) {
      _jumped = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToday(animate: false));
    }

    final scaleKey = _scales.entries.reduce((a, b) => (a.value - _dw).abs() < (b.value - _dw).abs() ? a : b).key;
    final toolbar = Padding(
      padding: const EdgeInsets.fromLTRB(M.side, M.top, M.side, 10),
      child: Row(children: [
        Expanded(
          child: SegTabs<String>(
            dense: true,
            items: [('week', tr('Week', 'Semana'), null), ('month', tr('Month', 'Mes'), null), ('quarter', tr('Quarter', 'Trimestre'), null)],
            value: scaleKey,
            onChanged: (k) {
              _setScale(_scales[k]!);
              _saveScale();
            },
          ),
        ),
        const SizedBox(width: 8),
        MRound(Ic.calendar, size: 36, tip: tr('Go to today', 'Ir a hoy'), onTap: _goToday),
        const SizedBox(width: 6),
        MRound(Ic.layers, size: 36, tip: tr('Group', 'Agrupar'), onTap: _groupMenu),
      ]),
    );

    if (lines.isEmpty) {
      return Column(children: [
        toolbar,
        Expanded(child: EmptyState(icon: Ic.timeline, title: tr('Your tasks along time', 'Tus tareas, a lo largo del tiempo'), subtitle: tr('Each task with a date is a bar.', 'Cada tarea con fecha es una barra.'), action: Btn(tr('Add a task for today', 'Añadir una tarea para hoy'), icon: Ic.plus, onTap: () => showMQuickAdd(context, Nav.instance.sel, day: dateOnly(DateTime.now()))))),
      ]);
    }

    final tops = List<double>.filled(lines.length, 0);
    var y = 0.0;
    var i0 = 0;
    while (i0 < lines.length) {
      final l = lines[i0];
      if (l.task == null || l.task!.begin == null) {
        tops[i0] = y;
        y += l.h;
        i0++;
        continue;
      }
      var j = i0;
      while (j < lines.length && lines[j].task != null && lines[j].task!.begin != null) {
        j++;
      }
      final run = [for (var k = i0; k < j; k++) k]
        ..sort((a, b) => _span(lines[a].task!, first).$1.compareTo(_span(lines[b].task!, first).$1));
      final ends = <double>[];
      for (final k in run) {
        final (a, b) = _span(lines[k].task!, first);
        var lane = ends.indexWhere((e) => e + 6 <= a);
        if (lane < 0) {
          lane = ends.length;
          ends.add(b);
        } else {
          ends[lane] = b;
        }
        tops[k] = y + lane * _rowH;
      }
      y += ends.length * _rowH;
      i0 = j;
    }
    final bodyH = y + 120 + MediaQuery.paddingOf(context).bottom;
    final minH = MediaQuery.sizeOf(context).height;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      toolbar,
      Expanded(
        child: LayoutBuilder(builder: (context, box) {
          return Listener(
            onPointerDown: (e) {
              _pointers[e.pointer] = e.localPosition;
              if (_pointers.length == 2) {
                final p = _pointers.values.toList();
                _pinch0 = (p[0].dx - p[1].dx).abs().clamp(24.0, double.infinity);
                _dw0 = _dw;
              }
            },
            onPointerMove: (e) {
              if (!_pointers.containsKey(e.pointer)) return;
              _pointers[e.pointer] = e.localPosition;
              if (_pointers.length == 2 && _pinch0 != null) {
                final p = _pointers.values.toList();
                final d = (p[0].dx - p[1].dx).abs().clamp(24.0, double.infinity);
                _setScale(_dw0 * d / _pinch0!, focusX: (p[0].dx + p[1].dx) / 2);
              }
            },
            onPointerUp: (e) {
              _pointers.remove(e.pointer);
              if (_pinch0 != null && _pointers.length < 2) {
                _pinch0 = null;
                _saveScale();
              }
            },
            onPointerCancel: (e) => _pointers.remove(e.pointer),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false, dragDevices: PointerDeviceKind.values.toSet()),
              child: SingleChildScrollView(
                controller: _h,
                scrollDirection: Axis.horizontal,
                physics: _dragId != null || _pinch0 != null ? const NeverScrollableScrollPhysics() : const ClampingScrollPhysics(),
                child: SizedBox(
                  width: canvasW,
                  height: box.maxHeight,
                  child: Column(children: [
                    SizedBox(
                      height: _headH,
                      child: AnimatedBuilder(
                        animation: _h,
                        builder: (_, _) => CustomPaint(size: Size(canvasW, _headH), painter: _Head(first, days, _dw, today, _h.hasClients ? _h.offset : 0)),
                      ),
                    ),
                    Expanded(
                      child: EdgeFade(
                        bottom: 0,
                        child: SingleChildScrollView(
                          controller: _v,
                          physics: _dragId != null || _pinch0 != null ? const NeverScrollableScrollPhysics() : null,
                          child: SizedBox(
                            width: canvasW,
                            height: math.max(bodyH, minH),
                            child: AnimatedBuilder(
                              animation: _h,
                              builder: (context, _) {
                                final off = _h.hasClients ? _h.offset : 0.0;
                                final vw = _h.hasClients && _h.position.hasViewportDimension ? _h.position.viewportDimension : box.maxWidth;
                                return Stack(clipBehavior: Clip.none, children: [
                                  Positioned.fill(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: _held == null ? null : () => setState(() => _held = null),
                                      child: CustomPaint(painter: _Grid(first, days, _dw, today, [for (var i = 0; i < lines.length; i++) if (lines[i].task == null) (tops[i], lines[i].h)])),
                                    ),
                                  ),
                                  for (final i in [for (var i = 0; i < lines.length; i++) if (lines[i].key != _held) i, for (var i = 0; i < lines.length; i++) if (lines[i].key == _held) i])
                                    if (lines[i].task == null)
                                      _group(lines[i], tops[i], off, vw, lines, i)
                                    else if (lines[i].task!.begin == null)
                                      _undated(lines[i], tops[i], off, vw)
                                    else
                                      _bar(context, lines[i], tops[i], first, off, vw),
                                ]);
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
        }),
      ),
    ]);
  }

  (double, double) _span(Task t, DateTime first) {
    final s0 = dateOnly(t.begin!), e0 = dateOnly(t.due ?? t.begin!);
    final ms = t.milestone;
    var left = _days(first, ms ? e0 : s0) * _dw;
    var right = (_days(first, e0) + 1) * _dw;
    if (ms) {
      final c = (left + right) / 2;
      left = c - _barH / 2;
      right = c + _barH / 2;
    }
    final tw = _textW(t.title).clamp(0.0, 220.0);
    final inside = !ms && right - left - 24 >= tw;
    return (left, inside ? right : right + 8 + tw + 6);
  }

  Widget _group(_Line l, double top, double off, double vw, List<_Line> lines, int i) {
    final open = !_collapsed.contains(l.key);
    return Positioned(
      left: off,
      width: vw,
      top: top,
      height: _groupH,
      child: MPress(
        onTap: () => setState(() => open ? _collapsed.add(l.key) : _collapsed.remove(l.key)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(M.side, 12, M.side, 4),
          child: Row(children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: l.color, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: Row(children: [
                Flexible(child: Text(l.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w700, color: C.text))),
                const SizedBox(width: 8),
                Text(l.key == '_undated' ? '${l.count}' : '${l.done}/${l.count}', style: TextStyle(fontSize: Fs.sm, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
            AnimatedRotation(turns: open ? .25 : 0, duration: const Duration(milliseconds: 200), child: Icon(Ic.chevronRight, size: 16, color: C.faint)),
          ]),
        ),
      ),
    );
  }

  Widget _undated(_Line l, double top, double off, double vw) {
    final t = l.task!;
    return Positioned(
      left: off + M.side,
      width: vw - M.side * 2,
      top: top + (_rowH - _barH) / 2,
      height: _barH,
      child: MPress(
        onTap: () => openTask(context, t),
        radius: 10,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: C.lineStrong)),
          child: Row(children: [
            Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, color: C.text2))),
            Text(tr('Set date', 'Poner fecha'), style: TextStyle(fontSize: Fs.xs, color: C.faint)),
          ]),
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, _Line l, double top, DateTime first, double off, double vw) {
    final t = l.task!;
    final s0 = dateOnly(t.begin!), e0 = dateOnly(t.due ?? t.begin!);
    final ms = t.milestone;
    final dragging = _dragId == t.id;
    final held = _held == t.id && !ms;
    final mode = dragging ? _dragMode : 'move';
    final drag = dragging ? _dragPx : 0.0;
    var left = _days(first, ms ? e0 : s0) * _dw;
    var right = (_days(first, e0) + 1) * _dw;
    final one = left + _dw, last = right - _dw;
    if (mode != 'end') left = mode == 'start' ? math.min(left + drag, last) : left + drag;
    if (mode != 'start') right = mode == 'end' ? math.max(right + drag, one) : right + drag;
    if (ms) {
      final c = (left + right) / 2;
      left = c - _barH / 2;
      right = c + _barH / 2;
    } else {
      left += 2;
      right -= 2;
      if (right - left < 10) right = left + 10;
    }
    final w = right - left;
    final c = l.color;
    final p = _progress(t);
    final done = t.isDone;
    final barTop = top + (_rowH - _barH) / 2;
    final shift = dragging ? _shift(t) : 0;
    final from = _plus(s0, mode == 'end' ? 0 : shift), to = _plus(e0, mode == 'start' ? 0 : shift);

    final labelStart = math.max(left + (w >= 24 ? 23 : 12), off + M.side);
    // El nombre va dentro si cabe en la parte de la barra que se ve; si la barra casi ha salido por la izquierda,
    // pasa a su derecha en vez de quedarse sin sitio y desaparecer.
    final inside = !ms && right - labelStart - 8 >= math.min(_textW(t.title), 220.0);
    final labelLeft = inside ? labelStart : right + (held ? 16 : 8);
    final labelW = inside ? right - labelStart - 8 : 226.0;

    final days = _days(from, to) + 1;
    final when = ms || days == 1 ? _d(to) : tr('${_d(from)} → ${_d(to)} · $days days', '${_d(from)} → ${_d(to)} · $days días');

    Widget grip(String side) => Positioned(
          key: ValueKey('grip-$side'),
          left: side == 'start' ? left - 30 : right - math.min(14, w / 3),
          top: dragging ? 24 : -6,
          width: 30 + math.min(14, w / 3),
          height: _barH + 12,
          child: Semantics(
            label: side == 'start' ? tr('Change the start', 'Cambiar el principio') : tr('Change the end', 'Cambiar el final'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onHorizontalDragStart: (_) => setState(() {
                _dragId = t.id;
                _dragMode = side;
                _dragPx = 0;
              }),
              onHorizontalDragUpdate: (d) => _pull(t, _dragPx + d.delta.dx),
              onHorizontalDragEnd: (_) => _commit(t),
              onHorizontalDragCancel: () => setState(() {
                _dragId = null;
                _dragPx = 0;
                _dragMode = 'move';
              }),
              child: Align(
                alignment: side == 'start' ? Alignment.centerRight : Alignment.centerLeft,
                child: Transform.translate(
                  offset: Offset((side == 'start' ? -1 : 1) * (math.min(14, w / 3) + 3), 0),
                  child: Container(width: 4, height: 18, decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(R.pill))),
                ),
              ),
            ),
          ),
        );

    return Positioned(
      key: ValueKey(t.id),
      left: 0,
      top: barTop - (dragging ? 30 : 0),
      width: math.max(right + 30, labelLeft + labelW) + 4,
      height: _barH + (dragging ? 30 : 0),
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          key: const ValueKey('bar'),
          left: left,
          top: dragging ? 30 : 0,
          width: w,
          height: _barH,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_held != null) setState(() => _held = null);
              openTask(context, t);
            },
            onLongPressStart: (_) {
              HapticFeedback.mediumImpact();
              setState(() {
                _held = t.id;
                _dragId = t.id;
                _dragMode = 'move';
                _dragPx = 0;
              });
            },
            onLongPressMoveUpdate: (d) => _pull(t, d.offsetFromOrigin.dx),
            onLongPressEnd: (_) => _commit(t),
            child: AnimatedScale(
              scale: dragging && mode == 'move' ? 1.04 : 1,
              duration: Mo.fast,
              child: TaskSpot(id: t.id, child: ms
                  ? Transform.rotate(
                      angle: math.pi / 4,
                      child: Container(
                        margin: const EdgeInsets.all(7),
                        decoration: BoxDecoration(color: done ? C.s7 : c, borderRadius: BorderRadius.circular(5)),
                      ),
                    )
                  : Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: C.light ? (done ? C.s6 : C.s7) : (done ? C.s3 : C.s6),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: dragging ? Sh.lifted : null,
                      ),
                      child: Stack(children: [
                        if (!done && p > 0)
                          Positioned.fill(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FractionallySizedBox(widthFactor: p, heightFactor: 1, child: ColoredBox(color: C.picked)),
                            ),
                          ),
                        if (w >= 24)
                          Positioned(left: 9, top: 0, bottom: 0, child: Center(child: Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: done ? C.ghost : c)))),
                      ]),
                    )),
            ),
          ),
        ),
        // Un nombre que empezaría fuera de la vista se cortaría a medias («…API»): mejor no pintarlo.
        if (labelW > 24 && labelLeft >= off)
          Positioned(
            key: const ValueKey('label'),
            left: labelLeft,
            top: dragging ? 30 : 0,
            width: labelW,
            height: _barH,
            child: IgnorePointer(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: t.title),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _label.copyWith(
                    color: done ? C.faint : (inside ? C.text : C.text2),
                    decoration: done ? TextDecoration.lineThrough : null,
                    decorationColor: C.faint,
                  ),
                ),
              ),
            ),
          ),
        if (held) ...[grip('start'), grip('end')],
        if (dragging)
          Positioned(
            key: const ValueKey('pill'),
            left: math.max(left, off + M.side),
            top: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(999)),
              child: Text(when, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w700, color: C.onPrimary, fontFeatures: [FontFeature.tabularFigures()])),
            ),
          ),
      ]),
    );
  }
}

class _Head extends CustomPainter {
  _Head(this.first, this.days, this.dw, this.today, this.off);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final double off;

  void _text(Canvas c, String s, Offset at, TextStyle st, {bool center = false}) {
    final tp = TextPainter(text: TextSpan(text: s, style: st), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, center ? at - Offset(tp.width / 2, 0) : at);
  }

  @override
  void paint(Canvas c, Size size) {
    final month = TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.text2, fontFamily: appFont);
    final dayN = TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted, fontFamily: appFont, fontFeatures: const [FontFeature.tabularFigures()]);
    final dayL = TextStyle(fontSize: Fs.micro, color: C.dim, fontFamily: appFont);
    String letter(DateTime d) => DateFormat('EEEEE', Lang.code).format(d).toUpperCase();
    final ti = _days(first, today);
    final step = dw >= 26 ? 1 : (dw >= 12 ? 7 : 0);

    final months = <(double, String)>[];
    for (var i = 0; i < days; i++) {
      final d = _plus(first, i);
      if (i == 0 || d.day == 1) months.add((i * dw, DateFormat(dw >= 12 ? 'MMMM' : (d.month == 1 || i == 0 ? 'MMM yyyy' : 'MMM'), Lang.code).format(d).replaceAll('.', '')));
    }
    for (var k = 0; k < months.length; k++) {
      final (x, label) = months[k];
      final next = k + 1 < months.length ? months[k + 1].$1 : size.width;
      var lx = math.max(x + 14, off + M.side);
      lx = math.min(lx, next - 90);
      if (lx < x) lx = x + 14;
      if (lx < off + 2) continue;
      _text(c, label[0].toUpperCase() + label.substring(1), Offset(lx, 6), month);
    }

    if (step == 0) {
      for (final (x, _) in months) {
        c.drawLine(Offset(x, 30), Offset(x, size.height - 6), Paint()..color = C.lineSoft);
      }
    } else {
      for (var i = 0; i < days; i++) {
        final d = _plus(first, i);
        if (step == 7 && d.weekday != 1) continue;
        final cx = i * dw + (step == 1 ? dw / 2 : 4);
        if (i == ti && step == 1) continue;
        if (step == 1) {
          _text(c, letter(d), Offset(cx, 28), dayL, center: true);
          _text(c, '${d.day}', Offset(cx, 40), dayN.copyWith(color: d.weekday > 5 ? C.faint : C.muted), center: true);
        } else {
          _text(c, '${d.day}', Offset(cx, 36), dayN);
        }
      }
    }
    final tx = ti * dw + dw / 2;
    if (step == 1) {
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(tx, 42), width: 30, height: 30), const Radius.circular(10)), Paint()..color = C.primary);
      _text(c, letter(today), Offset(tx, 28.5), dayL.copyWith(color: C.onPrimary.withValues(alpha: .6)), center: true);
      _text(c, '${today.day}', Offset(tx, 40), dayN.copyWith(color: C.onPrimary, fontWeight: FontWeight.w700), center: true);
    } else {
      c.drawCircle(Offset(tx, size.height - 6), 4, Paint()..color = C.text);
    }
  }

  @override
  bool shouldRepaint(_Head o) => o.off != off || o.dw != dw || o.first != first || o.days != days;
}

class _Grid extends CustomPainter {
  _Grid(this.first, this.days, this.dw, this.today, this.groups);
  final DateTime first;
  final int days;
  final double dw;
  final DateTime today;
  final List<(double, double)> groups;

  @override
  void paint(Canvas c, Size size) {
    final weekend = Paint()..color = C.veil(.024);
    final dot = Paint()..color = C.dim.withValues(alpha: .45);
    for (var i = 0; i < days; i++) {
      final d = _plus(first, i);
      if (dw >= 12 && d.weekday >= 6) c.drawRect(Rect.fromLTWH(i * dw, 0, dw, size.height), weekend);
      if ((dw >= 12 && d.weekday == 1) || (dw < 12 && d.day == 1)) {
        for (var y = 4.0; y < size.height; y += 8) {
          c.drawCircle(Offset(i * dw, y), .9, dot);
        }
      }
    }
    final x = _days(first, today) * dw + dw / 2;
    c.drawLine(Offset(x, 0), Offset(x, size.height), Paint()
      ..color = const Color(0x66999999)
      ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_Grid o) => o.dw != dw || o.days != days || o.first != first || o.groups.length != groups.length;
}
