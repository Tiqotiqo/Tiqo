import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';

import '../logic/reminders.dart';
import '../ui/common.dart' show fmtTime, haptic;
import '../ui/focus/focus_view.dart';
import 'desk/live.dart' show alertIcon;
import 'desk/parts.dart';
import 'icons.dart';
import 'lang.dart';
import 'nav.dart';
import 'theme.dart';

class AppIsland extends StatefulWidget {
  const AppIsland({super.key, required this.onOpen});
  final void Function(Alert a) onOpen;

  static final resting = ValueNotifier<bool>(false);
  static const restRoom = 34.0 + Sp.sm;

  @override
  State<AppIsland> createState() => _AppIslandState();
}

class _Item {
  const _Item({required this.id, required this.icon, required this.title, required this.sub, required this.acts, this.tint, this.alert});
  final String id;
  final IconData icon;
  final String title;
  final String sub;
  final Color? tint;
  final List<(String, IconData?, VoidCallback)> acts;
  final Alert? alert;
}

class _AppIslandState extends State<AppIsland> with TickerProviderStateMixin {
  static const _pill = Size(76, 34);
  static final _spring = SpringDescription.withDampingRatio(mass: 1, stiffness: 280, ratio: .8);
  static final _calm = SpringDescription.withDampingRatio(mass: 1, stiffness: 320, ratio: 1);

  late final AnimationController _in, _open;
  Timer? _rest;
  Set<String> _seen = {};
  _Item? _item;
  bool _wide = false;
  int _done = FocusController.instance.doneCount;
  bool _focusDone = false;
  double _drag = 0;

  Reminders get _r => Reminders.instance;
  FocusController get _f => FocusController.instance;

  @override
  void initState() {
    super.initState();
    _in = AnimationController.unbounded(vsync: this);
    _open = AnimationController.unbounded(vsync: this);
    _r.addListener(_changed);
    _f.addListener(_focus);
    if (_r.pending.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _changed() : null);
  }

  @override
  void dispose() {
    _r.removeListener(_changed);
    _f.removeListener(_focus);
    _rest?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) => AppIsland.resting.value = false);
    _in.dispose();
    _open.dispose();
    super.dispose();
  }

  void _go(AnimationController c, double to) {
    if (Isl.still) {
      c.value = to;
    } else {
      c.animateWith(SpringSimulation(to > c.value ? _spring : _calm, c.value, to, c.velocity, snapToEnd: true));
    }
  }

  void _focus() {
    if (_f.doneCount > _done && Nav.instance.dest != Dest.focus && !_f.autoNext) {
      _focusDone = true;
      _changed(fresh: true);
    } else if (_focusDone && _f.running) {
      _focusDone = false;
      _changed();
    }
    _done = _f.doneCount;
  }

  _Item? _pick() {
    final a = _r.pending.firstOrNull;
    if (a != null) {
      final can = a.taskId != null || a.noteId != null || a.bookId != null;
      return _Item(
        id: a.key,
        icon: alertIcon(a),
        title: a.title,
        sub: [if (a.body.trim().isNotEmpty) a.body.trim(), fmtTime(a.at)].join(' · '),
        alert: a,
        acts: [
          if (can) (a.bookId != null ? tr('I read', 'He leído') : tr('Done', 'Hecho'), Ic.check, () => _r.done(a)),
          if (can) ('10 min', Ic.clock, () => _r.snooze(a, const Duration(minutes: 10))),
          (tr('Open', 'Abrir'), null, () => widget.onOpen(a)),
        ],
      );
    }
    if (!_focusDone) return null;
    final rest = _f.phase != FocusPhase.work;
    return _Item(
      id: 'focus:$_done',
      icon: IcF.timer,
      tint: Dk.green,
      title: rest ? tr('Session complete', 'Sesión completada') : tr('Break\'s over', 'Se acabó el descanso'),
      sub: rest ? tr('Time for a break', 'Toca descansar') : tr('Ready for another one?', '¿Vamos con otra?'),
      acts: [
        (rest ? tr('Take a break', 'Descansar') : tr('Start', 'Empezar'), IcF.play, _f.start),
        (tr('Not now', 'Ahora no'), null, _drop),
      ],
    );
  }

  void _changed({bool fresh = false}) {
    if (!mounted) return;
    final keys = {for (final a in _r.pending) a.key};
    final isNew = fresh || keys.difference(_seen).isNotEmpty;
    _seen = keys;
    final next = _pick();
    if (next == null) {
      _rest?.cancel();
      if (_item == null) return;
      _wide = false;
      AppIsland.resting.value = false;
      _go(_open, 0);
      _go(_in, 0);
      return setState(() {});
    }
    setState(() => _item = next);
    _go(_in, 1);
    if (isNew || _wide) {
      _expand();
    } else if (!_wide) {
      AppIsland.resting.value = true;
    }
  }

  void _expand() {
    AppIsland.resting.value = false;
    setState(() => _wide = true);
    _go(_open, 1);
    _rest?.cancel();
    _rest = Timer(const Duration(seconds: 9), _shrink);
  }

  void _shrink() {
    if (!mounted) return;
    _rest?.cancel();
    if (_r.pending.isEmpty) return _drop();
    AppIsland.resting.value = true;
    setState(() {
      _wide = _focusDone = false;
      _item = _pick() ?? _item;
    });
    _go(_open, 0);
  }

  void _drop() {
    _focusDone = false;
    _changed();
  }

  void _act(VoidCallback f) {
    haptic();
    f();
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    if (item == null) return const SizedBox.shrink();
    final width = (MediaQuery.sizeOf(context).width - Sp.lg * 2).clamp(240.0, 420.0);
    final gone = _pick() == null;
    return AnimatedBuilder(
      animation: Listenable.merge([_in, _open]),
      builder: (_, child) {
        final i = _in.value, o = _open.value;
        if (gone && i <= .01) return const SizedBox.shrink();
        final drag = _drag < 0 ? _drag * .5 : _drag * .12;
        return Opacity(
          opacity: i.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - i) * -28 + drag),
            child: Transform.scale(
              alignment: Alignment.topCenter,
              scale: .8 + .2 * i,
              child: DecoratedBox(
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(_radius(o)), boxShadow: Sh.modal),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(_radius(o)), border: Border.all(color: C.light ? Colors.transparent : Isl.line)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(_radius(o)),
                    child: ColoredBox(
                      color: Colors.black,
                      child: _Grow(from: _pill, v: o, child: child!),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _wide ? (item.alert == null ? null : () => _act(() => widget.onOpen(item.alert!))) : () => _act(_expand),
        onVerticalDragUpdate: (d) => setState(() => _drag += d.delta.dy),
        onVerticalDragCancel: () => setState(() => _drag = 0),
        onVerticalDragEnd: (d) {
          final up = _drag < -24 || (d.primaryVelocity ?? 0) < -200, down = _drag > 16;
          setState(() => _drag = 0);
          if (up && _wide) {
            _shrink();
          } else if (up && item.alert != null) {
            _r.dismiss(item.alert!);
          } else if (down && !_wide) {
            _expand();
          }
        },
        child: SizedBox(
          width: width,
          child: Stack(alignment: Alignment.topCenter, children: [
            _faded(_wide, _card(item)),
            _faded(!_wide, _small(item)),
          ]),
        ),
      ),
    );
  }

  double _radius(double v) => lerpDouble(_pill.height / 2, 30, v.clamp(0.0, 1.0))!;

  Widget _faded(bool on, Widget child) => IgnorePointer(
        ignoring: !on,
        child: ExcludeSemantics(
          excluding: !on,
          child: AnimatedOpacity(opacity: on ? 1 : 0, duration: Isl.still ? Duration.zero : (on ? Mo.panel : Mo.fast), curve: Mo.enter, child: child),
        ),
      );

  Widget _small(_Item x) {
    final n = _r.pending.length;
    return Semantics(
      button: true,
      label: x.title,
      child: SizedBox.fromSize(
        size: _pill,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(x.icon, size: 16, color: x.tint ?? Dk.amber),
          if (n > 0) ...[const SizedBox(width: Sp.sm), Text('$n', textScaler: TextScaler.noScaling, style: islText(Fs.sm))],
        ]),
      ),
    );
  }

  Widget _card(_Item x) {
    final n = _r.pending.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg, Sp.xl, Sp.sm),
      child: IslSwap(
        child: Column(key: ValueKey(x.id), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(x.icon, size: 15, color: x.tint ?? Dk.amber),
            const SizedBox(width: 6),
            Expanded(child: Text(x.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, color: x.tint ?? Dk.amber))),
            if (n > 1) ...[
              const SizedBox(width: Sp.sm),
              Text(tr('1 of $n', '1 de $n'), style: islText(Fs.sm, color: Isl.muted)),
            ],
          ]),
          const SizedBox(height: 2),
          Text(x.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: islText(Fs.xl, w: FontWeight.w700, h: 1.2).copyWith(letterSpacing: -.5)),
          const SizedBox(height: Sp.xs),
          Row(children: [
            for (final (i, (label, icon, run)) in x.acts.indexed) ...[
              if (i > 0) const SizedBox(width: Sp.xl),
              Flexible(child: IslWord(label, icon: icon, main: i == 0, height: 48, onTap: () => _act(run))),
            ],
          ]),
        ]),
      ),
    );
  }
}

class _Grow extends SingleChildRenderObjectWidget {
  const _Grow({required this.from, required this.v, required super.child});
  final Size from;
  final double v;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGrow(from, v);

  @override
  void updateRenderObject(BuildContext context, _RenderGrow r) => r
    ..from = from
    ..v = v;
}

class _RenderGrow extends RenderShiftedBox {
  _RenderGrow(this.from, this._v) : super(null);
  Size from;
  double _v;
  set v(double x) {
    if (x == _v) return;
    _v = x;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints.loosen(), parentUsesSize: true);
    final full = child!.size;
    size = constraints.constrain(Size(
      (from.width + (full.width - from.width) * _v).clamp(from.width * .8, constraints.maxWidth),
      (from.height + (full.height - from.height) * _v).clamp(from.height * .8, double.infinity),
    ));
    (child!.parentData! as BoxParentData).offset = Offset((size.width - full.width) / 2, 0);
  }
}
