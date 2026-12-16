import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../ui/common.dart';
import '../ui/focus/focus_view.dart';
import 'icons.dart';
import 'nav.dart';
import 'theme.dart';
import 'lang.dart';

class IslandBus extends ChangeNotifier {
  IslandBus._();
  static final instance = IslandBus._();
  bool attached = false;
  String? text;
  IconData? icon;
  Color? color;
  bool undo = false;
  Timer? _t;

  void flash(String t, {IconData? icon, Color? color, bool undo = false}) {
    text = t;
    this.icon = icon;
    this.color = color;
    this.undo = undo;
    _t?.cancel();
    _t = Timer(Duration(milliseconds: undo ? 4200 : 2600), () {
      text = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void clear() {
    _t?.cancel();
    text = null;
    notifyListeners();
  }
}

class Island extends StatefulWidget {
  const Island({super.key});

  @override
  State<Island> createState() => _IslandState();
}

class _IslandState extends State<Island> with SingleTickerProviderStateMixin {
  bool _open = false;
  late final Timer _clock;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
    IslandBus.instance.attached = true;
    IslandBus.instance.addListener(_on);
    _clock = Timer.periodic(const Duration(seconds: 20), (_) => mounted ? setState(() {}) : null);
  }

  void _on() => mounted ? setState(() {}) : null;

  @override
  void dispose() {
    IslandBus.instance.attached = false;
    IslandBus.instance.removeListener(_on);
    _clock.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Task? _next(AppState s) {
    final now = DateTime.now();
    final list = s.tasks.values.where((t) => t.isOpen && t.due != null && dateOnly(t.due!) == dateOnly(now)).toList()
      ..sort((a, b) {
        if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
        return a.due!.compareTo(b.due!);
      });
    final timed = list.where((t) => t.hasTime && t.due!.isAfter(now.subtract(const Duration(minutes: 30))));
    return timed.isNotEmpty ? timed.first : (list.isEmpty ? null : list.first);
  }

  String _mmss(int secs) => '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final f = context.watch<FocusController>();
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final bus = IslandBus.instance;
    final now = DateTime.now();
    final next = _next(s);
    final focusOn = f.running || f.elapsed > 0;
    final secs = f.stopwatch ? f.elapsed : f.remaining;
    final flash = bus.text != null;
    if (f.running && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!f.running && _pulse.isAnimating) {
      _pulse.stop();
    }

    late final double w, h;
    late final Widget body;
    late final String key;
    if (flash && !_open) {
      key = 'flash';
      w = min(460, 90 + bus.text!.length * 7.6 + (bus.undo ? 90 : 0));
      h = 40;
      body = Row(children: [
        const SizedBox(width: 14),
        Icon(bus.icon ?? IcF.circleCheck, size: 17, color: bus.color ?? tq.accent),
        const SizedBox(width: 10),
        Expanded(child: Text(bus.text!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: Fs.sm))),
        if (bus.undo)
          GestureDetector(
            onTap: () {
              AppState.instance.undo();
              bus.clear();
            },
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
              child: Text(tr('Undo', 'Deshacer'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: Fs.xs)),
            ),
          )
        else
          const SizedBox(width: 14),
      ]);
    } else if (_open) {
      key = 'open';
      w = 380;
      h = focusOn ? 150 : 118;
      body = Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(fmtTime(now), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600)),
            const SizedBox(width: 10),
            Expanded(child: Text(fmtShortDay(now, now), style: TextStyle(color: Colors.white.withValues(alpha: .5), fontWeight: FontWeight.w500))),
            _IBtn(Ic.plus, () => Nav.instance.quickAddFocus.requestFocus(), tr('New task', 'Nueva tarea')),
          ]),
          const SizedBox(height: 10),
          if (focusOn)
            Row(children: [
              _Dot(color: f.running ? C.green : Colors.white38, pulse: f.running ? _pulse : null),
              const SizedBox(width: 10),
              Text(_mmss(secs), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: Fs.base, fontWeight: FontWeight.w600)),
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: f.progress.clamp(0, 1), minHeight: 5, backgroundColor: Colors.white12, color: C.green),
                ),
              ),
              const SizedBox(width: 8),
              _IBtn(f.running ? IcF.pause : IcF.play, () => f.running ? f.pause() : f.start(), f.running ? tr('Pause', 'Pausa') : tr('Resume', 'Seguir')),
              _IBtn(Ic.skipForward, f.skip, tr('Skip', 'Saltar')),
            ]),
          if (focusOn) const SizedBox(height: 10),
          Row(children: [
            Icon(next == null ? IcF.circleCheck : Ic.circleDashed, size: 16, color: next == null ? C.green : Colors.white54),
            const SizedBox(width: 10),
            Expanded(
              child: Text(next == null ? tr('Nothing pending today', 'Nada pendiente hoy') : next.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: Fs.md)),
            ),
            if (next != null && next.hasTime)
              Text(fmtTime(next.due!), style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: Colors.white.withValues(alpha: .5), fontSize: Fs.xs)),
            if (next != null)
              _IBtn(Ic.check, () {
                haptic(true);
                AppState.instance.complete(next);
              }, tr('Complete', 'Completar')),
            if (!focusOn)
              _IBtn(IcF.play, () {
                if (next != null) f.setTask(next.id);
                f.start();
              }, tr('Start Focus', 'Empezar Focus')),
          ]),
        ]),
      );
    } else if (focusOn) {
      key = 'focus';
      w = 190;
      h = 34;
      body = Row(children: [
        const SizedBox(width: 12),
        _Dot(color: f.running ? C.green : Colors.white38, pulse: f.running ? _pulse : null),
        const SizedBox(width: 9),
        Text(_mmss(secs), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], color: Colors.white, fontSize: Fs.sm, fontWeight: FontWeight.w600)),
        const Spacer(),
        SizedBox(
          width: 60,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: f.progress.clamp(0, 1), minHeight: 4, backgroundColor: Colors.white12, color: C.green),
          ),
        ),
        const SizedBox(width: 12),
      ]);
    } else {
      key = 'idle';
      final due = next != null && next.hasTime ? next.due!.difference(now).inMinutes : null;
      final soon = due != null && due >= -5 && due <= 60;
      w = soon ? 250 : 118;
      h = 30;
      body = Row(children: [
        const SizedBox(width: 12),
        Container(width: 6, height: 6, decoration: BoxDecoration(color: soon ? tq.accent : Colors.white38, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        if (soon)
          Expanded(
            child: Text(due <= 0 ? tr('Now · ${next!.title}', 'Ahora · ${next.title}') : tr('In $due min · ${next!.title}', 'En $due min · ${next.title}'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: Fs.xs)),
          )
        else ...[
          Text(fmtTime(now), style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: Colors.white.withValues(alpha: .85), fontSize: Fs.xs)),
          const Spacer(),
          Text('${s.countFor(const Sel.smart(SmartList.today))}', style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], color: Colors.white.withValues(alpha: .45), fontSize: Fs.xs)),
        ],
        const SizedBox(width: 12),
      ]);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _open = true),
      onExit: (_) => setState(() => _open = false),
      child: GestureDetector(
        onTap: () => setState(() => _open = !_open),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 560),
          curve: springBouncy,
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(_open ? 26 : h / 2),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: .5), blurRadius: _open ? 40 : 16, offset: const Offset(0, 6)),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Mo.enter,
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .92, end: 1.0).animate(a), child: c)),
            layoutBuilder: (cur, prev) => Stack(alignment: Alignment.center, children: [...prev, if (cur != null) cur]),
            child: OverflowBox(
              key: ValueKey(key),
              minWidth: w,
              maxWidth: w,
              minHeight: h,
              maxHeight: h,
              child: SizedBox(width: w, height: h, child: body),
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, this.pulse});
  final Color color;
  final Animation<double>? pulse;
  @override
  Widget build(BuildContext context) {
    if (pulse == null) return Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
    return AnimatedBuilder(
      animation: pulse!,
      builder: (_, __) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: color.withValues(alpha: .3 + pulse!.value * .5), blurRadius: 4 + pulse!.value * 8)],
        ),
      ),
    );
  }
}

class _IBtn extends StatelessWidget {
  const _IBtn(this.icon, this.onTap, this.tip);
  final IconData icon;
  final VoidCallback onTap;
  final String tip;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tip,
        child: Pressable(
          onTap: onTap,
          scale: .85,
          child: Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.only(left: 4),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), shape: BoxShape.circle),
            child: Icon(icon, size: 15, color: Colors.white),
          ),
        ),
      );
}
