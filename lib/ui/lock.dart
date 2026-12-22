import 'dart:convert';
import 'dart:math' show max, pi, sin;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/icons.dart';
import '../data/app_state.dart';
import 'kit.dart';
import 'mascot.dart';
import '../app/lang.dart';

String pinHash(String pin, String salt) {
  int fnv(String text, int seed) {
    var h = seed;
    for (final b in utf8.encode(text)) {
      h ^= b;
      h = (h * 0x193 + ((h << 24) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    }
    return h;
  }

  final a = fnv('$salt:$pin', 0x811c9dc5);
  final b = fnv('$pin:$salt:${a.toRadixString(16)}', 0x01000193);
  return '${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
}

class AppLock extends ChangeNotifier {
  AppLock._();
  static final instance = AppLock._();

  bool _locked = true;
  DateTime? _away;

  bool get enabled => AppState.instance.setting<String?>('pinHash', null) != null;
  bool get locked => enabled && _locked;

  bool unlock(String pin) {
    final s = AppState.instance;
    final ok = pinHash(pin, s.setting('pinSalt', '')) == s.setting('pinHash', '');
    if (ok) {
      _locked = false;
      notifyListeners();
    }
    return ok;
  }

  void lock() {
    _locked = true;
    notifyListeners();
  }

  void setPin(String? pin) {
    final s = AppState.instance;
    if (pin == null || pin.isEmpty) {
      s.setSetting('pinHash', null);
      s.setSetting('pinSalt', null);
    } else {
      final salt = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      s.setSetting('pinSalt', salt);
      s.setSetting('pinHash', pinHash(pin, salt));
    }
    _locked = false;
    notifyListeners();
  }

  void paused() => _away = DateTime.now();

  void resumed() {
    final mins = AppState.instance.setting('lockAfter', 5);
    if (enabled && _away != null && DateTime.now().difference(_away!).inMinutes >= mins) lock();
    _away = null;
  }
}

class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    AppLock.instance.addListener(_changed);
    _life = AppLifecycleListener(onHide: AppLock.instance.paused, onShow: AppLock.instance.resumed);
  }

  @override
  void dispose() {
    AppLock.instance.removeListener(_changed);
    _life.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) => AppLock.instance.locked ? const _LockScreen() : widget.child;
}

class _LockScreen extends StatelessWidget {
  const _LockScreen();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Sp.xl),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (AppState.instance.setting('mascot', true)) const Mascot(mood: TiqoMood.sleep, size: 76) else const Icon(Ic.lock, size: 28, color: C.faint),
              const SizedBox(height: Sp.md),
              Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(now)), style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              const SizedBox(height: Sp.x2),
              PinPad(
                title: tr('Enter your PIN', 'Introduce tu PIN'),
                wrong: tr('Wrong PIN. Try again', 'PIN incorrecto. Prueba otra vez'),
                live: true,
                onPin: AppLock.instance.unlock,
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Teclado de PIN: cada cifra enciende un punto y, si falla, los puntos dicen que no.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.title, required this.wrong, required this.onPin, this.live = false});
  final String title;
  final String wrong;

  /// Prueba solo desde la cuarta cifra, sin esperar a confirmar.
  final bool live;
  final bool Function(String) onPin;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  String _pin = '';
  bool _wrong = false;

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title) _pin = '';
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _key(String k) {
    if (k != '<' && _pin.length >= 8) return;
    HapticFeedback.selectionClick();
    setState(() {
      _wrong = false;
      if (k == '<') {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else {
        _pin += k;
      }
    });
    if (!widget.live || _pin.length < 4) return;
    if (widget.onPin(_pin)) return;
    if (_pin.length == 8) _fail();
  }

  void _fail() {
    HapticFeedback.heavyImpact();
    if (!reduceMotion) _shake.forward(from: 0);
    setState(() {
      _wrong = true;
      _pin = '';
    });
  }

  void _submit() {
    if (_pin.length < 4) return;
    if (!widget.onPin(_pin)) _fail();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final c = e.character;
    if (c != null && RegExp(r'^\d$').hasMatch(c)) {
      _key(c);
    } else if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _key('<');
    } else if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _submit();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _button(String k) {
    final ready = _pin.length >= 4;
    if (k == '<' || k == 'ok') {
      final off = k == '<' ? _pin.isEmpty : !ready;
      return AnimatedOpacity(
        duration: Mo.fast,
        opacity: off ? 0 : 1,
        child: IgnorePointer(
          ignoring: off,
          child: Semantics(
            button: true,
            label: k == '<' ? tr('Delete digit', 'Borrar cifra') : tr('Confirm', 'Confirmar'),
            child: Hover(
              onTap: () => k == 'ok' ? _submit() : _key(k),
              r: R.pill,
              scale: .92,
              color: k == 'ok' ? C.primary : null,
              hoverColor: k == 'ok' ? const Color(0x14000000) : C.hover,
              builder: (h) => Center(child: Icon(k == 'ok' ? Ic.check : SolarIconsOutline.backspace, size: 22, color: k == 'ok' ? C.onPrimary : (h ? C.text : C.muted))),
            ),
          ),
        ),
      );
    }
    return Hover(
      onTap: () => _key(k),
      r: R.pill,
      scale: .92,
      color: C.s4,
      builder: (h) => Center(child: Text(k, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: C.text, fontFeatures: [FontFeature.tabularFigures()]))),
    );
  }

  @override
  Widget build(BuildContext context) => Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSwitcher(
            duration: Mo.base,
            child: Text(
              _wrong ? widget.wrong : widget.title,
              key: ValueKey('$_wrong${widget.title}'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: _wrong ? C.late : C.text, letterSpacing: -.2),
            ),
          ),
          const SizedBox(height: Sp.xl),
          AnimatedBuilder(
            animation: _shake,
            builder: (_, child) => Transform.translate(offset: Offset(sin(_shake.value * pi * 6) * 9 * (1 - _shake.value), 0), child: child),
            child: SizedBox(
              height: 16,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < max(4, _pin.length); i++)
                  SizedBox(
                    width: 24,
                    child: Center(
                      child: AnimatedContainer(
                        duration: Mo.base,
                        curve: Mo.pop,
                        width: i < _pin.length ? 13 : 9,
                        height: i < _pin.length ? 13 : 9,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: i < _pin.length ? C.text : (_wrong ? C.late.withValues(alpha: .5) : C.s7)),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: Sp.xl),
          SizedBox(
            width: 236,
            child: GridView.count(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: Sp.md,
              crossAxisSpacing: Sp.md,
              children: [for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '<', '0', 'ok']) _button(k)],
            ),
          ),
        ]),
      );
}

/// Pide un PIN nuevo dos veces, en la misma caja.
Future<String?> askNewPin(BuildContext context) => showSqDialog<String>(context, width: 340, builder: (_) => const _NewPin());

class _NewPin extends StatefulWidget {
  const _NewPin();

  @override
  State<_NewPin> createState() => _NewPinState();
}

class _NewPinState extends State<_NewPin> {
  String? _first;

  bool _take(String pin) {
    if (_first == null) {
      setState(() => _first = pin);
      return true;
    }
    if (pin != _first) return false;
    Navigator.pop(context, pin);
    return true;
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.x2, Sp.xl, Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PinPad(
            title: _first == null ? tr('Choose a PIN', 'Elige un PIN') : tr('Repeat it', 'Repítelo'),
            wrong: tr('They don\'t match. Repeat it', 'No coinciden. Repítelo'),
            onPin: _take,
          ),
          const SizedBox(height: Sp.lg),
          Text(tr('4 to 8 digits. If you forget it, there is no way to recover it.', 'De 4 a 8 cifras. Si lo olvidas, no hay forma de recuperarlo.'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xs, color: C.faint, height: 1.45)),
          if (_first != null) ...[const SizedBox(height: Sp.sm), Btn(tr('Start over', 'Empezar de nuevo'), ghost: true, dense: true, onTap: () => setState(() => _first = null))],
        ]),
      );
}
