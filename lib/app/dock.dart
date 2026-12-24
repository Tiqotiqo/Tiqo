import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../mobile/m_kit.dart';
import '../mobile/m_menu.dart' show showMMenu;
import '../ui/motion/motion.dart' show markOrigin, spotOf;
import 'icons.dart';
import 'lang.dart';
import 'nav.dart';
import 'theme.dart';

final _lead = SpringDescription.withDampingRatio(mass: 1, stiffness: 700, ratio: .82);
final _trail = SpringDescription.withDampingRatio(mass: 1, stiffness: 320, ratio: .82);

const dockHeight = 62.0;
/// El mismo margen que el contenido de las pantallas (M.side), a los dos lados.
const dockMargin = 16.0;
const dockMax = 480.0;
const _inset = 6.0;

const _mark = 16.0;

const defaultTabs = [Dest.today, Dest.calendar, Dest.habits, Dest.notes];

const _fallback = [Dest.today, Dest.calendar, Dest.habits, Dest.notes, Dest.focus, Dest.upcoming, Dest.tasks, Dest.countdowns];

List<Dest> dockTabs(AppState s) {
  final raw = s.setting<String>('mobileTabs4', '');
  final list = raw.isEmpty ? defaultTabs : [for (final n in raw.split(',')) ...Dest.values.where((d) => d.name == n)];
  final out = <Dest>[for (final d in list) if (destOn(d) && d != Dest.home) d];
  for (final d in _fallback) {
    if (out.length >= 4) break;
    if (!out.contains(d) && destOn(d)) out.add(d);
  }
  return out.take(4).toList();
}

void pinToDock(Dest d, {int? at}) {
  final s = AppState.instance;
  final tabs = dockTabs(s);
  if (tabs.contains(d)) return;
  final next = [...tabs];
  if (at != null && at >= 0 && at < next.length) {
    next[at] = d;
  } else {
    next[next.length - 1] = d;
  }
  s.setSetting('mobileTabs4', next.map((x) => x.name).join(','));
}

IconData destBold(Dest d) => switch (d) {
      Dest.home => IcF.house,
      Dest.today => IcF.sun,
      Dest.upcoming => IcF.calendarRange,
      Dest.calendar => IcF.calendarDays,
      Dest.tasks => IcF.squareCheck,
      Dest.habits => IcF.flame,
      Dest.board => IcF.board,
      Dest.focus => IcF.timer,
      Dest.matrix => IcF.layoutGrid,
      Dest.countdowns => IcF.hourglass,
      Dest.stats => IcF.chartColumn,
      Dest.settings => IcF.settings,
      Dest.personalize => IcF.palette,
      Dest.notes => IcF.notebook,
      Dest.canvas => IcF.sketch,
      Dest.study => IcF.student,
      Dest.files => IcF.files,
      Dest.ai => IcF.chatAi,
      Dest.library => IcF.book2,
      Dest.data => IcF.database,
    };

IconData destLine(Dest d) => switch (d) {
      Dest.home => Ic.house,
      Dest.today => Ic.sun,
      Dest.upcoming => Ic.calendarRange,
      Dest.calendar => Ic.calendarDays,
      Dest.tasks => Ic.squareCheck,
      Dest.habits => Ic.flame,
      Dest.board => Ic.board,
      Dest.focus => Ic.timer,
      Dest.matrix => Ic.layoutGrid,
      Dest.countdowns => Ic.hourglass,
      Dest.stats => Ic.chartColumn,
      Dest.settings => Ic.settings,
      Dest.personalize => Ic.palette,
      Dest.notes => Ic.notebook,
      Dest.canvas => Ic.sketch,
      Dest.study => Ic.student,
      Dest.files => Ic.files,
      Dest.ai => Ic.chatAi,
      Dest.library => Ic.book2,
      Dest.data => Ic.database,
    };

bool get _scene => Nav.instance.dest == Dest.focus && AppState.instance.setting<String>('focusBgScene', '').isNotEmpty;
bool get _light => C.light && !_scene;
Color get _ink => _scene ? Dk.text : C.text;

class Dock extends StatefulWidget {
  const Dock({super.key, required this.child, this.fab, this.selection});
  final Widget child;
  final Widget? fab;
  final Widget? selection;

  @override
  State<Dock> createState() => _DockState();
}

class _DockState extends State<Dock> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final _from = AnimationController.unbounded(vsync: this);
  late final _to = AnimationController.unbounded(vsync: this);
  late final _shown = AnimationController(vsync: this, duration: const Duration(milliseconds: 200), value: 1);
  late final _press = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  late final _tug = AnimationController(vsync: this, duration: Mo.base);
  late final _compact = AnimationController(vsync: this, duration: const Duration(milliseconds: 350));
  double _scrollAcc = 0;
  Dest? _lastDest;

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.metrics.axis != Axis.vertical || n.scrollDelta == null) return false;
    final d = n.scrollDelta!;
    if (n.metrics.pixels <= 8) {
      _scrollAcc = 0;
      if (_compact.value > 0 && _compact.status != AnimationStatus.reverse) _compact.reverse();
      return false;
    }
    _scrollAcc = (d > 0) == (_scrollAcc > 0) ? _scrollAcc + d : d;
    if (_scrollAcc > 24 && _compact.status != AnimationStatus.forward && _compact.value < 1) _compact.forward();
    if (_scrollAcc < -24 && _compact.status != AnimationStatus.reverse && _compact.value > 0) _compact.reverse();
    return false;
  }
  double _slot = 70;
  int _lastIndex = -1;
  int _target = -1;
  int _down = -1;
  bool _placed = false;
  bool _holding = false;

  bool _kb = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    final v = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final kb = v != null && v.viewInsets.bottom > 0;
    if (kb != _kb && mounted) setState(() => _kb = kb);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _from.dispose();
    _to.dispose();
    _shown.dispose();
    _press.dispose();
    _compact.dispose();
    _tug.dispose();
    super.dispose();
  }

  void _glide(int i) {
    _target = i;
    if (i < 0) {
      _shown.reverse();
      return;
    }
    if (_shown.value == 0) {
      _from.value = i.toDouble();
      _to.value = i.toDouble();
    }
    _shown.forward();
    final right = i > (_from.value + _to.value) / 2;
    _from.animateWith(SpringSimulation(right ? _trail : _lead, _from.value, i.toDouble(), _from.velocity));
    _to.animateWith(SpringSimulation(right ? _lead : _trail, _to.value, i.toDouble(), _to.velocity));
  }

  void _go(Dest d) {
    HapticFeedback.selectionClick();
    Nav.instance.go(d);
  }

  double _at(Offset local, int n) => ((local.dx - _inset) / _slot - .5).clamp(0, n - 1).toDouble();

  void _hold(LongPressStartDetails d, int n) {
    _holding = true;
    _press.forward();
    _shown.forward();
    final x = _at(d.localPosition, n);
    _from.value = x;
    _to.value = x;
    _lastIndex = x.round();
    HapticFeedback.selectionClick();
  }

  void _drag(LongPressMoveUpdateDetails d, int n) {
    final x = _at(d.localPosition, n);
    _from.value = x;
    _to.value = x;
    final i = x.round();
    if (i != _lastIndex) {
      _lastIndex = i;
      HapticFeedback.selectionClick();
    }
  }

  double _up = 0;

  void _lift(DragUpdateDetails d) {
    if (_up < 0) return;
    _up = _max(0, _up - d.delta.dy);
    _tug.value = _up / 44;
    if (_up >= 44) _openMenu();
  }

  void _openMenu() {
    _up = -1;
    _tug.reverse();
    showMMenu(context);
  }

  void _letGo(double velocity) {
    if (_up > 0 && velocity < -400) {
      _openMenu();
    } else {
      _tug.reverse();
    }
    _up = 0;
  }

  void _drop(List<Dest> tabs) {
    _holding = false;
    _press.reverse();
    final i = ((_from.value + _to.value) / 2).round().clamp(0, tabs.length - 1);
    _glide(i);
    if (tabs[i] != Nav.instance.dest) _go(tabs[i]);
  }

  void _tap(TapUpDetails d, List<Dest> tabs) {
    final i = _at(d.localPosition, tabs.length).round();
    if (tabs[i] != Nav.instance.dest) _go(tabs[i]);
    setState(() => _down = -1);
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = context.watch<AppState>();
    final tabs = dockTabs(s);
    final n = tabs.length;
    final active = tabs.indexOf(nav.dest);
    if (_lastDest != nav.dest) {
      _lastDest = nav.dest;
      _scrollAcc = 0;
      if (_compact.value > 0) _compact.reverse();
    }
    if (!_placed) {
      _placed = true;
      _from.value = _to.value = active < 0 ? 0 : active.toDouble();
      _shown.value = active < 0 ? 0 : 1;
      _target = active;
    } else if (!_holding && active != _target) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_holding) _glide(active);
      });
    }
    final bottom = MediaQuery.paddingOf(context).bottom;
    final selecting = nav.selecting && widget.selection != null && !_kb;
    final hide = nav.dockHidden || _kb || selecting;
    final reserved = hide && !selecting ? bottom : dockHeight + dockMargin + 6 + bottom;
    final screenW = _min(MediaQuery.sizeOf(context).width, dockMax + dockMargin * 2);
    final side = (MediaQuery.sizeOf(context).width - screenW) / 2 + dockMargin;

    return Stack(fit: StackFit.expand, children: [
      Positioned.fill(
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: MediaQuery.paddingOf(context).copyWith(bottom: reserved)),
          child: NotificationListener<ScrollUpdateNotification>(onNotification: _onScroll, child: widget.child),
        ),
      ),
      if (!hide && !_scene) Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: reserved + 10,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [for (final a in C.light ? const [.0, .3, .8] : const [.0, .15, .6]) M.bg.withValues(alpha: a)], stops: const [0, .5, 1]),
            ),
          ),
        ),
      ),
      if (!hide) Positioned(
        left: side,
        right: side,
        bottom: 6 + bottom,
        height: dockHeight,
        child: AnimatedBuilder(
          animation: Listenable.merge([_from, _to, _press, _shown, _compact, _tug]),
          builder: (context, _) {
            final c = Mo.move.transform(_compact.value);
            final squeeze = 22.0 * c;
            final height = dockHeight - 10 * c;
            final fabW = widget.fab != null ? height + 10 : 0.0;
            final barW = screenW - dockMargin * 2 - fabW - squeeze * 2;
            _slot = (barW - _inset * 2) / n;
            final press = Mo.enter.transform(_press.value);
            final lensH = height - _inset * 2 + 2 * press;
            final trim = lerpDouble(0, _max(0, (_slot - lensH * 1.35) / 2), c)!;
            final left = _inset + _slot * _from.value + trim;
            final right = _inset + _slot * (_to.value + 1) - trim;
            return Transform.translate(offset: Offset(0, -12 * Mo.enter.transform(_tug.value)), child: Padding(padding: EdgeInsets.symmetric(horizontal: squeeze), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                    TapGestureRecognizer.new,
                    (t) => t
                      ..onTapDown = ((d) => setState(() => _down = _at(d.localPosition, n).round()))
                      ..onTapCancel = (() => setState(() => _down = -1))
                      ..onTapUp = ((d) => _tap(d, tabs)),
                  ),
                  VerticalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
                    VerticalDragGestureRecognizer.new,
                    (v) => v
                      ..onUpdate = _lift
                      ..onEnd = ((d) => _letGo(d.primaryVelocity ?? 0))
                      ..onCancel = (() => _letGo(0)),
                  ),
                  LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                    () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 220)),
                    (p) => p
                      ..onLongPressStart = ((d) {
                        setState(() => _down = -1);
                        _hold(d, n);
                      })
                      ..onLongPressMoveUpdate = ((d) => _drag(d, n))
                      ..onLongPressEnd = ((_) => _drop(tabs))
                      ..onLongPressCancel = (() => _drop(tabs)),
                  ),
                },
                child: DockGlass(
                  width: barW,
                  height: height,
                  child: Stack(clipBehavior: Clip.none, children: [
                    if (_shown.value > 0 && press > 0)
                      Positioned(
                        left: left,
                        width: _max(0, right - left),
                        top: (height - lensH) / 2,
                        height: lensH,
                        child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(lensH / 2), color: C.veil(.08 * press))),
                      ),
                    if (_shown.value > 0)
                      Positioned(
                        left: _inset + _slot * (_from.value + .5) - _mark / 2,
                        width: _max(0, _slot * (_to.value - _from.value) + _mark),
                        bottom: lerpDouble(5, 7, c),
                        height: 2.5,
                        child: Opacity(opacity: _shown.value, child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: _ink))),
                      ),
                    Positioned.fill(
                      left: _inset,
                      right: _inset,
                      child: Row(children: [
                        for (var i = 0; i < n; i++)
                          _Item(
                            dest: tabs[i],
                            width: _slot,
                            lit: (1 - (((_from.value + _to.value) / 2) - i).abs()).clamp(0.0, 1.0) * _shown.value,
                            down: _down == i,
                            named: 1 - c,
                          ),
                      ]),
                    ),
                  ]),
                ),
              ),
              if (widget.fab != null) ...[
                const SizedBox(width: 10),
                SizedBox(
                  width: height,
                  height: height,
                  child: widget.fab,
                ),
              ],
            ])));
          },
        ),
      ),
      if (selecting)
        Positioned(
          left: 0,
          right: 0,
          bottom: 6 + bottom,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 320),
            curve: Mo.enter,
            builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: child)),
            child: widget.selection!,
          ),
        ),
    ]);
  }
}

double _max(double a, double b) => a > b ? a : b;
double _min(double a, double b) => a < b ? a : b;

class DockAdd extends StatefulWidget {
  const DockAdd({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  State<DockAdd> createState() => _DockAddState();
}

class _DockAddState extends State<DockAdd> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('New task', 'Nueva tarea'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) {
            setState(() => _down = false);
            HapticFeedback.selectionClick();
            markOrigin(spotOf(context));
            widget.onTap();
          },
          child: LayoutBuilder(
            builder: (context, box) => DockGlass(
              width: box.maxWidth,
              height: box.maxHeight,
              child: Center(
                child: AnimatedRotation(
                  turns: _down ? .125 : 0,
                  duration: Duration(milliseconds: _down ? 120 : 320),
                  curve: _down ? Mo.enter : Mo.pop,
                  child: AnimatedScale(
                    scale: _down ? .86 : 1,
                    duration: Duration(milliseconds: _down ? 120 : 320),
                    curve: _down ? Mo.enter : Mo.pop,
                    child: Icon(Ic.mAddRounded, size: 28, color: _scene ? _ink : Tq.of(context).accent),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class DockGlass extends StatelessWidget {
  const DockGlass({super.key, required this.child, this.width, this.height, this.radius, this.bottomRadius});
  final Widget child;
  final double? width;
  final double? height;
  final double? radius;
  final double? bottomRadius;

  @override
  Widget build(BuildContext context) {
    final top = Radius.circular(radius ?? (height ?? 60) / 2);
    final bottom = Radius.circular(bottomRadius ?? radius ?? (height ?? 60) / 2);
    final r = BorderRadius.vertical(top: top, bottom: bottom);
    // Cristal: desenfoque fuerte que además aviva el color de lo que pasa por debajo, relleno muy translúcido,
    // y un canto que coge luz arriba y se apaga hacia abajo. Nada de halos: la luz está en el borde, no alrededor.
    final light = _light;
    return Container(
      width: width,
      height: height,
      decoration: light ? _Shade(r) : BoxDecoration(
        borderRadius: r,
        boxShadow: const [
          BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 12), spreadRadius: -4),
          BoxShadow(color: Color(0x33000000), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ImageFilter.compose(outer: light ? _clear : _vivid, inner: ImageFilter.blur(sigmaX: 14, sigmaY: 14)),
          child: CustomPaint(
            foregroundPainter: _Rim(r, light),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: r,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: light ? const [Color(0x80FFFFFF), Color(0x52FFFFFF)] : const [Color(0x1FFFFFFF), Color(0x17FFFFFF)],
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

const _vivid = ColorFilter.matrix([
  .955, -.371, -.038, 0, 0, //
  -.110, .695, -.038, 0, 0, //
  -.110, -.371, 1.028, 0, 0, //
  0, 0, 0, 1, 0,
]);

const _clear = ColorFilter.matrix([
  .930, -.300, -.030, 0, 102, //
  -.090, .720, -.030, 0, 102, //
  -.090, -.300, .990, 0, 102, //
  0, 0, 0, 1, 0,
]);

class _Shade extends Decoration {
  const _Shade(this.r);
  final BorderRadius r;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _ShadePainter(r);

  @override
  bool operator ==(Object other) => other is _Shade && other.r == r;
  @override
  int get hashCode => r.hashCode;
}

class _ShadePainter extends BoxPainter {
  _ShadePainter(this.r);
  final BorderRadius r;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rr = r.toRRect(offset & configuration.size!);
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rr.outerRect.inflate(60))
      ..addRRect(rr));
    canvas.drawRRect(rr.deflate(4).shift(const Offset(0, 10)), Paint()
      ..color = const Color(0x2E1C1812)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13));
    canvas.drawRRect(rr.shift(const Offset(0, 1)), Paint()
      ..color = const Color(0x1F1C1812)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4));
    canvas.restore();
  }
}

/// El canto del cristal: un trazo que brilla arriba y casi desaparece abajo, y un hilo de luz por dentro del borde superior.
class _Rim extends CustomPainter {
  const _Rim(this.r, this.light);
  final BorderRadius r;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = r.toRRect(rect).deflate(.5);
    if (light) {
      canvas.drawRRect(rr, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0x0D000000), Color(0x1F000000)],
        ).createShader(rect));
      canvas.drawRRect(rr.deflate(1), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFFFFF), Color(0x59FFFFFF), Color(0x99FFFFFF)], stops: [0, .5, 1]).createShader(rect));
      return;
    }
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Color(0x26FFFFFF), Dk.active, Dk.hover, Dk.active],
          stops: [0, .38, .7, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Rim old) => old.r != r || old.light != light;
}

class _Item extends StatelessWidget {
  const _Item({required this.dest, required this.width, required this.lit, required this.down, required this.named});
  final Dest dest;
  final double width;
  final double lit;
  final bool down;

  final double named;

  @override
  Widget build(BuildContext context) {
    final label = destShort(dest);
    final tint = Color.lerp(_ink.withValues(alpha: _scene ? .66 : .5), _ink, lit)!;
    return Semantics(
      button: true,
      selected: lit > .5,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: AnimatedScale(
          scale: down ? .86 : 1,
          duration: Duration(milliseconds: down ? 90 : 260),
          curve: down ? Mo.enter : Mo.pop,
          child: Padding(padding: const EdgeInsets.only(bottom: 5), child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [
            SizedBox(
              width: 26,
              height: 26,
              child: Stack(alignment: Alignment.center, children: [
                Opacity(opacity: 1 - lit, child: Icon(destLine(dest), size: 24, color: tint)),
                Opacity(opacity: lit, child: Icon(destBold(dest), size: 24, color: tint)),
              ]),
            ),
            ClipRect(
              child: Align(
                heightFactor: named,
                child: Opacity(
                  opacity: named,
                  child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.micro, height: 1.35, fontWeight: lit > .5 ? FontWeight.w700 : FontWeight.w600, color: tint)),
                ),
              ),
            ),
          ])),
        ),
      ),
    );
  }
}
