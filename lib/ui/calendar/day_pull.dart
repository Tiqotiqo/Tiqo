part of 'calendar_view.dart';

class _DayPull extends StatefulWidget {
  const _DayPull({required this.onShift, required this.child});
  final ValueChanged<int> onShift;
  final Widget child;

  @override
  State<_DayPull> createState() => _DayPullState();
}

class _DayPullState extends State<_DayPull> with SingleTickerProviderStateMixin {
  static const _far = 64.0;
  late final AnimationController _x;
  double _raw = 0;
  bool _past = false;

  @override
  void initState() {
    super.initState();
    _x = AnimationController.unbounded(vsync: this, value: 0);
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  void _move(DragUpdateDetails d) {
    _raw += d.delta.dx;
    _x.value = reduceMotion ? 0 : _raw.sign * 96 * (1 - exp(-_raw.abs() / 110));
    final past = _raw.abs() > _far;
    if (past != _past) {
      _past = past;
      haptic();
    }
  }

  void _drop(double v) {
    final flung = v.abs() > 250 && (_raw == 0 || v.sign == _raw.sign);
    final go = flung || (_past && v * _raw.sign > -250);
    final dir = (flung ? v : _raw) < 0 ? 1 : -1;
    if (go && !_past) haptic();
    _raw = 0;
    _past = false;
    if (go) {
      _x.value = 0;
      widget.onShift(dir);
    } else if (reduceMotion) {
      _x.value = 0;
    } else {
      _x.animateWith(SpringSimulation(Spr.back, _x.value, 0, v * .4));
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) {
          _x.stop();
          _raw = 0;
          _past = false;
        },
        onHorizontalDragUpdate: _move,
        onHorizontalDragEnd: (e) => _drop(e.primaryVelocity ?? 0),
        onHorizontalDragCancel: () => _drop(0),
        child: AnimatedBuilder(
          animation: _x,
          child: widget.child,
          builder: (_, child) => Opacity(
            opacity: 1 - (_x.value.abs() / 96 * .35).clamp(0, .35),
            child: Transform.translate(offset: Offset(_x.value, 0), child: child),
          ),
        ),
      );
}
