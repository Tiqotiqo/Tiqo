import 'dart:async';
import 'dart:math' as math;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app/lang.dart';
import '../../app/native/win_native.dart' show isDesktop;
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../ai/ask_tiqo.dart' show askTiqo;
import '../common.dart' show Entrance, toast;
import '../focus/focus_view.dart';
import '../kit.dart' show reduceMotion;
import '../mascot.dart';
import '../../logic/tiqo_context.dart';
import '../../data/models.dart' show Task;
import 'tiqo_files.dart';
import 'tiqo_mind.dart';
import 'tiqo_talk.dart';

/// Tiqo suelto por el escritorio: pasea, se deja coger, vuela si lo lanzas y a veces tiene algo que decirte.
class MascotPet extends StatefulWidget {
  const MascotPet({super.key});

  @override
  State<MascotPet> createState() => _MascotPetState();
}

class _MascotPetState extends State<MascotPet> with SingleTickerProviderStateMixin {
  static const size = 64.0;
  late final Ticker _ticker;
  final _rnd = math.Random();
  final _frame = ValueNotifier<int>(0);
  Duration _last = Duration.zero;

  double _x = -1, _y = 0;
  Offset? _air;
  bool _held = false;
  double _tilt = 0, _tiltV = 0, _squash = 0, _squashV = 0, _pull = 0;

  double _dir = 1, _walk = 6, _pause = 0, _react = 0, _quiet = 14;
  TiqoMood _mood = TiqoMood.walk;
  TiqoMood _rest = TiqoMood.idle;
  double _minX = 0, _maxX = 0, _floor = 0;
  Dest? _dest;
  bool _side = Nav.instance.sidebar && Nav.instance.hasSidebar;

  String? _say;
  TiqoTip? _tip;
  int _sayGen = 0;
  double _rub = 0;
  int _rubs = 0;
  DateTime _rubAt = DateTime(0);
  final _wins = <DateTime>[];

  final _keys = <DateTime>[];
  int _typed = 0;
  bool _praised = false;
  bool _food = false;
  bool _chewing = false;
  double _top = 0;
  bool _high = false;
  FocusPhase _phase = FocusController.instance.phase;
  String? _session = FocusController.instance.lastSession;

  Offset? get _pin {
    final v = AppState.instance.setting<List>('mascotPin', const []);
    if (v.length != 2) return null;
    return Offset((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }

  @override
  void initState() {
    super.initState();
    TiqoGaze.join();
    _ticker = createTicker(_tick);
    if (MascotMotion.on) _ticker.start();
    MascotCheer.cue.addListener(_cheer);
    MascotPoke.cue.addListener(_poke);
    Nav.instance.addListener(_onNav);
    FocusController.instance.addListener(_onFocus);
    TiqoTalk.open.addListener(_onPanel);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    _letGo?.cancel();
    TiqoTalk.catching = false;
    TiqoGaze.leave();
    MascotCheer.cue.removeListener(_cheer);
    MascotPoke.cue.removeListener(_poke);
    Nav.instance.removeListener(_onNav);
    FocusController.instance.removeListener(_onFocus);
    TiqoTalk.open.removeListener(_onPanel);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _set(TiqoMood m) {
    if (m != _mood && mounted) setState(() => _mood = m);
  }

  void _act(TiqoMood m, double secs) {
    _react = secs;
    _set(m);
  }

  void _talk(String text, [int ms = 3000]) {
    final g = ++_sayGen;
    setState(() {
      _say = text;
      _tip = null;
    });
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted && g == _sayGen) setState(() => _say = null);
    });
  }

  void _offer(TiqoTip tip) {
    _talk(tip.text, 14000);
    _tip = tip;
    tipSeen(tip.id);
    _act(TiqoMood.point, 3);
    _pause = 14;
  }

  void _take(TiqoTip tip) {
    final s = AppState.instance;
    final from = s.undoDepth;
    _sayGen++;
    setState(() => _say = _tip = null);
    if (tip.id == 'cards') return _open(ask: tr('Help me study', 'Ayúdame a estudiar'));
    tip.run();
    _act(TiqoMood.happy, 1.65);
    final c = Nav.instance.navigatorKey.currentContext;
    if (c != null && s.undoDepth > from) toast(c, tr('Done', 'Hecho'), undo: true);
  }

  void _cheer() {
    if (_held || _air != null) return;
    final now = DateTime.now();
    _wins
      ..removeWhere((t) => now.difference(t).inMinutes >= 5)
      ..add(now);
    final clear = openOn(now).isEmpty && lateTasks(now).isEmpty;
    _squashV -= 5;
    if (clear) {
      _act(TiqoMood.dance, 3.2);
      if (!FocusController.instance.running) _talk(tr('Today is all done!', '¡Hoy ya está todo!'));
    } else if (_wins.length % 3 == 0) {
      _act(TiqoMood.love, 2.4);
      if (!FocusController.instance.running) _talk(tr('${_wins.length} in a row!', '¡${_wins.length} seguidas!'));
    } else {
      _act(TiqoMood.happy, 1.65);
    }
  }

  void _poke() {
    const pool = [TiqoMood.wave, TiqoMood.happy, TiqoMood.dance, TiqoMood.love];
    final m = pool[_rnd.nextInt(pool.length)];
    _squashV += 6;
    _act(m, m == TiqoMood.dance ? 2.1 : 1.6);
  }

  /// Pasarle el ratón por encima de un lado a otro es acariciarlo.
  void _stroke(double dx) {
    if (_held || _air != null || dx == 0) return;
    final now = DateTime.now();
    if (now.difference(_rubAt).inMilliseconds > 700) _rubs = 0;
    _rubAt = now;
    if (dx.sign != _rub.sign) _rubs++;
    _rub = dx;
    if (_rubs >= 5) {
      _rubs = 0;
      _act(TiqoMood.love, 2.6);
    }
  }

  /// Mientras el panel está abierto está dentro; al cerrarlo vuelve a su sitio de un salto.
  void _onPanel() {
    if (!mounted) return;
    _sayGen++;
    _food = false;
    setState(() => _say = _tip = null);
    if (TiqoTalk.open.value) return;
    _squashV += 5;
    _pause = 2.5;
    _act(TiqoMood.wave, 1.1);
  }

  /// Solo cuenta a qué ritmo se escribe, nunca qué.
  bool _onKey(KeyEvent e) {
    if (e is! KeyDownEvent || (e.character ?? '').trim().isEmpty) return false;
    final now = DateTime.now();
    _keys.add(now);
    if (_keys.length > 8) _keys.removeAt(0);
    _typed = now.difference(_keys.first).inSeconds > 6 ? 1 : _typed + 1;
    return false;
  }

  bool get _typing => _keys.length >= 8 && DateTime.now().difference(_keys.last).inMilliseconds < 1500 && _keys.last.difference(_keys.first).inMilliseconds < 2400;

  void _onFocus() {
    final f = FocusController.instance;
    final ended = _phase == FocusPhase.work && f.phase != FocusPhase.work && f.lastSession != _session;
    _phase = f.phase;
    _session = f.lastSession;
    if (!ended || !mounted || _held || _air != null) return;
    _act(TiqoMood.proud, 3);
    if (f.running) return _talk(tr('That\'s a round! Now breathe.', '¡Una menos! Ahora respira.'));
    _talk(tr('That\'s a round! ${f.remaining ~/ 60} minutes off?', '¡Una menos! ¿${f.remaining ~/ 60} minutos de descanso?'), 14000);
    _tip = TiqoTip('rest', _say!, tr('Rest', 'Descansar'), f.start);
  }

  Rect get _rect => Rect.fromLTWH(_x < 0 ? _minX : _x, _y, size, size);

  void _open({List<TiqoFile> files = const [], Task? task, String? ask}) {
    final c = Nav.instance.navigatorKey.currentContext ?? context;
    unawaited(askTiqo(c, files: files, task: task, from: _rect));
    if (ask != null) unawaited(TiqoTalk.instance.send(ask));
  }

  /// Un archivo se acerca: abre la boca. Se avisa para que nadie más lo recoja si cae sobre él.
  void _smell(Offset at) {
    final near = (at - _rect.center).distance < 96;
    _letGo?.cancel();
    TiqoTalk.catching = near;
    if (at.dx != _rect.center.dx && !near) _dir = (at.dx - _rect.center.dx).sign;
    TiqoGaze.at = at;
    TiqoGaze.last = DateTime.now();
    if (near == _food) return;
    setState(() => _food = near);
    if (near) _squashV -= 4;
  }

  Timer? _letGo;

  // En Linux el aviso de salida llega antes que el de soltar: se espera un poco para que nadie más lo recoja.
  void _lost() {
    _letGo?.cancel();
    _letGo = Timer(const Duration(milliseconds: 600), () => TiqoTalk.catching = false);
    if (_food) setState(() => _food = false);
  }

  Future<void> _eat(DropDoneDetails d) async {
    final mine = (d.localPosition - _rect.center).distance < 96;
    _lost();
    if (_food) setState(() => _food = false);
    if (!mine || _chewing) return;
    _chewing = true;
    _squashV += 7;
    _act(TiqoMood.eat, 2.4);
    final (r, _) = await (readDrop(d.files), Future<void>.delayed(const Duration(milliseconds: 700))).wait;
    _chewing = false;
    if (!mounted) return;
    if (r.$1.isEmpty) {
      _act(TiqoMood.scared, 1.6);
      return _talk(r.$2.firstOrNull ?? tr('That one is empty.', 'Ese está vacío.'), 4200);
    }
    _open(files: r.$1);
  }

  static bool _hidden(Dest? d) => d == Dest.canvas || d == Dest.board;

  void _onNav() {
    final d = Nav.instance.dest;
    final side = Nav.instance.sidebar && Nav.instance.hasSidebar;
    if (side != _side && mounted) setState(() => _side = side);
    if (d == _dest) return;
    final hide = _hidden(d) != _hidden(_dest);
    _dest = d;
    _rest = tiqoRest(d);
    if (hide && mounted) setState(() {});
    if (_react <= 0 && !_held && _air == null) {
      _pause = 2.5 + _rnd.nextDouble() * 2;
      _set(_rest);
    }
  }

  void _springs(double dt) {
    final aim = _held ? (_pull * .0009).clamp(-.6, .6) : 0.0;
    _tiltV += ((aim - _tilt) * 170 - _tiltV * 9) * dt;
    _tilt += _tiltV * dt;
    _squashV += (-_squash * 340 - _squashV * 13) * dt;
    _squash = (_squash + _squashV * dt).clamp(-.35, .35);
    _pull *= math.exp(-dt * 9);
  }

  void _fly(double dt) {
    var v = _air! + Offset(0, 2600 * dt);
    _x += v.dx * dt;
    _y += v.dy * dt;
    if (_x < _minX || _x > _maxX) {
      _x = _x.clamp(_minX, _maxX);
      v = Offset(-v.dx * .55, v.dy);
      _tiltV += v.dx.sign * 5;
    }
    if (_y < 0) {
      _y = 0;
      v = Offset(v.dx, v.dy.abs() * .4);
    }
    _top = math.min(_top, _y);
    if (!_high && v.dy > 0 && _y - _top > _floor * .45) {
      _high = true;
      _set(TiqoMood.scared);
    }
    if (_y >= _floor) {
      _y = _floor;
      _squashV += (v.dy / 260).clamp(0.0, 8.0);
      if (v.dy > 420) {
        v = Offset(v.dx * .7, -v.dy * .42);
      } else {
        _air = null;
        _pause = 1;
        _act(TiqoMood.dizzy, 1.9);
        if (_high) _talk([tr('Again! Again!', '¡Otra vez! ¡Otra vez!'), tr('I saw my whole life go by. It was all ticks.', 'He visto pasar mi vida. Eran todo tics.'), tr('The ground is very hard here.', 'Qué duro está el suelo aquí.')][_rnd.nextInt(3)], 2600);
        _high = false;
        return;
      }
    }
    _air = v;
  }

  void _tick(Duration e) {
    // Paseando le bastan 30 cuadros por segundo; solo volando o en la mano va al ritmo de la pantalla.
    if (_air == null && !_held && (e - _last).inMilliseconds < 32) return;
    final dt = ((e - _last).inMicroseconds / 1e6).clamp(0.0, .034);
    _last = e;
    if (_maxX <= _minX) return;
    if (_x < 0) _x = _minX + (_maxX - _minX) * .3;
    if (reduceMotion) {
      if (_air != null) {
        _air = null;
        _y = _floor;
        _frame.value++;
      }
      return;
    }
    final before = (_x, _y, _tilt, _squash);
    _springs(dt);
    if (_air != null) {
      _fly(dt);
    } else if (!_held) {
      _live(dt);
    }
    if (before != (_x, _y, _tilt, _squash)) _frame.value++;
  }

  void _live(double dt) {
    if (_react > 0) {
      _react -= dt;
      if (_react <= 0) {
        _pause = math.max(_pause, 1.5);
        _set(_rest);
      }
      return;
    }
    if (_food) return _set(TiqoMood.hungry);
    if (FocusController.instance.running) return _set(TiqoMood.focus);
    if (_typing) return _set(TiqoMood.write);
    if (_mood == TiqoMood.write || _mood == TiqoMood.hungry) {
      _pause = math.max(_pause, 1.5);
      _set(_rest);
      if (_typed > 700 && !_praised) {
        _praised = true;
        _act(TiqoMood.proud, 2.6);
        _talk(tr('What a run! Save some ink.', '¡Menuda racha! Guarda algo de tinta.'));
      }
    }

    final still = TiqoGaze.still.inSeconds;
    if (_mood == TiqoMood.sleep && _rest != TiqoMood.sleep) {
      if (still < 2) _act(TiqoMood.stretch, 1.6);
      return;
    }
    if (still > 180) return _set(TiqoMood.sleep);

    _quiet -= dt;
    if (_quiet <= 0) {
      _quiet = 60;
      final nav = Navigator.maybeOf(Nav.instance.navigatorKey.currentContext ?? context);
      final tip = _say == null && still < 60 && !(nav?.canPop() ?? false) ? tiqoTip() : null;
      if (tip != null) {
        _quiet = 25 * 60;
        return _offer(tip);
      }
    }

    // Si te acercas, se para y te mira.
    final at = TiqoGaze.at;
    final near = at != null && still < 4 && (at - Offset(_x + size / 2, _y + size / 2)).distance < 110;
    if (_pin != null || near) {
      if (_mood == TiqoMood.walk) _set(_rest);
      _pause = math.max(_pause, .8);
      return;
    }
    if (_pause > 0) {
      _pause -= dt;
      if (_mood == TiqoMood.walk || _mood == TiqoMood.focus) _set(_rest);
      if (_mood == _rest && _rest == TiqoMood.idle && _pause > 2 && _rnd.nextDouble() < dt * .25) {
        _act(_rnd.nextBool() ? TiqoMood.look : TiqoMood.stretch, 2.6);
      }
      if (_pause <= 0) {
        _walk = 4 + _rnd.nextDouble() * 7;
        if (_rnd.nextDouble() < .4) _dir = -_dir;
      }
      return;
    }
    _set(TiqoMood.walk);
    var x = _x + _dir * 44 * dt;
    if (x <= _minX || x >= _maxX) {
      x = x.clamp(_minX, _maxX);
      _dir = -_dir;
    }
    _x = x;
    _walk -= dt;
    if (_walk <= 0) {
      _pause = 3 + _rnd.nextDouble() * 5;
      _rest = tiqoRest(Nav.instance.dest);
    }
  }

  void _release(Offset v, Size screen) {
    final had = _pin != null;
    // Con impulso sale volando; soltado con cuidado, se sienta ahí.
    if (v.distance > 700 && _ticker.isActive && !reduceMotion) {
      if (had) AppState.instance.setSetting('mascotPin', const []);
      setState(() {
        _held = false;
        _top = _y;
        _air = Offset(v.dx.clamp(-2200, 2200), v.dy.clamp(-2000, 2000));
        if (v.dx != 0) _dir = v.dx.sign;
      });
      return;
    }
    AppState.instance.setSetting('mascotPin', [_x / screen.width, _y / screen.height]);
    setState(() {
      _held = false;
      _mood = TiqoMood.idle;
    });
    _react = 0;
    _squashV += 4;
    if (!had) _talk(tr('I\'ll stay here. Double-click and I\'ll walk again.', 'Aquí me quedo. Doble clic y vuelvo a pasear.'));
  }

  @override
  Widget build(BuildContext context) {
    final on = context.select<AppState, bool>((s) => s.setting('mascot', true) && s.setting('mascotWalk', true));
    if (!on) {
      _ticker.muted = true;
      return const SizedBox.shrink();
    }
    final screen = MediaQuery.sizeOf(context);
    return ListenableBuilder(
        listenable: Listenable.merge([MascotStage.zen, TiqoTalk.open]),
        builder: (context, _) {
          // Si no se le ve, tampoco gasta.
          final gone = screen.width < 700 || _hidden(Nav.instance.dest) || MascotStage.zen.value || TiqoTalk.open.value;
          _ticker.muted = gone;
          return gone ? const SizedBox.shrink() : _stage(context, screen);
        });
  }

  Widget _stage(BuildContext context, Size screen) {
    final railed = context.select<AppState, bool>((s) => s.setting('layout', 'studio') == 'studio');
    // Con el panel de listas abierto pasea a su derecha: su pie se toca.
    final panel = context.select<AppState, double>((s) => s.setting('sideSide', 'left') == 'left' ? (s.setting<num>('sideWidth', 264.0)).toDouble() + 8 : 0);
    _minX = (railed ? 70 : 12) + (railed && _side && screen.width > 760 ? panel : 0);
    _maxX = screen.width - size - 12;
    _floor = screen.height - size - 3;
    final pin = _pin;
    if (!_held && _air == null) {
      if (pin != null) {
        _x = (pin.dx * screen.width).clamp(0.0, screen.width - size);
        _y = (pin.dy * screen.height).clamp(0.0, screen.height - size - 4);
      } else {
        _y = _floor;
        if (_x > _maxX) _x = _maxX;
        if (_x >= 0 && _x < _minX) _x = _minX;
      }
    }
    final body = MouseRegion(
      cursor: _held ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
      onHover: (e) => _stroke(e.delta.dx),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _poke();
          _open();
        },
        onDoubleTap: pin == null
            ? null
            : () {
                AppState.instance.setSetting('mascotPin', const []);
                setState(() => _air = const Offset(0, -500));
                _talk(tr('Off for a walk!', '¡A pasear!'));
              },
        onPanStart: (_) => setState(() {
          _held = true;
          _air = null;
          _mood = TiqoMood.held;
          _say = _tip = null;
        }),
        onPanUpdate: (d) {
          _x = (_x + d.delta.dx).clamp(0.0, screen.width - size);
          _y = (_y + d.delta.dy).clamp(0.0, screen.height - size - 4);
          _pull = (_pull + d.delta.dx * 40).clamp(-900, 900);
          _frame.value++;
        },
        onPanEnd: (d) => _release(d.velocity.pixelsPerSecond, screen),
        onPanCancel: () {
          if (_held) _release(Offset.zero, screen);
        },
        child: Semantics(button: true, label: tr('Tiqo: ask him anything', 'Tiqo: pídele lo que quieras'), child: Mascot(mood: _food ? TiqoMood.hungry : _mood, size: size, flip: _dir < 0 && pin == null && !_held)),
      ),
    );
    // Una tarea soltada encima abre el panel con ella delante.
    final mouth = DragTarget<String>(
      onWillAcceptWithDetails: (d) {
        final ok = AppState.instance.tasks.containsKey(d.data);
        if (ok) setState(() => _food = true);
        return ok;
      },
      onLeave: (_) => setState(() => _food = false),
      onAcceptWithDetails: (d) {
        setState(() => _food = false);
        final t = AppState.instance.tasks[d.data];
        if (t == null) return;
        _squashV += 6;
        _act(TiqoMood.eat, 1.4);
        _open(task: t);
      },
      builder: (_, _, _) => body,
    );
    final say = _say;
    final stage = AnimatedBuilder(
      animation: _frame,
      child: mouth,
      builder: (context, child) {
        final x = _x < 0 ? _minX : _x;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: x,
            top: _y,
            child: Transform(
              alignment: _held ? const Alignment(-.2, -.6) : const Alignment(-.24, .8),
              transform: Matrix4.identity()
                ..rotateZ(_tilt)
                ..scaleByDouble(1 + _squash * .8, 1 - _squash, 1, 1),
              child: child,
            ),
          ),
          if (say != null)
            Positioned.fill(
              child: CustomSingleChildLayout(
                delegate: _Above(Rect.fromLTWH(x, _y, size, size)),
                child: Entrance(
                  key: ValueKey(say),
                  offset: 6,
                  child: _tip == null
                      ? IgnorePointer(child: MascotBubble(text: say))
                      : MascotBubble(
                          text: say,
                          action: _tip!.action,
                          onAction: () => _take(_tip!),
                          onClose: () {
                            _sayGen++;
                            setState(() => _say = _tip = null);
                            _pause = 1;
                          },
                        ),
                ),
              ),
            ),
        ]);
      },
    );
    if (!isDesktop) return stage;
    return DropTarget(
      onDragEntered: (d) => _smell(d.localPosition),
      onDragUpdated: (d) => _smell(d.localPosition),
      onDragExited: (_) => _lost(),
      onDragDone: _eat,
      child: stage,
    );
  }
}

class _Above extends SingleChildLayoutDelegate {
  _Above(this.pet);
  final Rect pet;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = (pet.center.dx - child.width / 2 - 8).clamp(12.0, math.max(12.0, size.width - child.width - 12)).toDouble();
    final up = pet.top - child.height - 6;
    return Offset(x, up < 8 ? pet.bottom + 6 : up);
  }

  @override
  bool shouldRelayout(_Above o) => o.pet != pet;
}
