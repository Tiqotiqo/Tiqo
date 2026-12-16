import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/icons.dart';
import '../app/tokens.dart';
import '../data/app_state.dart';
import 'kit.dart' show Hover;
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
  String _pin = '';
  bool _wrong = false;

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

  void _key(String k) {
    setState(() {
      _wrong = false;
      if (k == '<') {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else if (_pin.length < 8) {
        _pin += k;
      }
    });
    if (_pin.length >= 4 && AppLock.instance.unlock(_pin)) {
      _pin = '';
    } else if (_pin.length == 8) {
      setState(() {
        _wrong = true;
        _pin = '';
      });
    }
  }

  void _submit() {
    if (!AppLock.instance.unlock(_pin)) {
      HapticFeedback.heavyImpact();
      setState(() {
        _wrong = true;
        _pin = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AppLock.instance.locked) return widget.child;
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        final c = e.character;
        if (c != null && RegExp(r'^\d$').hasMatch(c)) {
          _key(c);
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.backspace) {
          _key('<');
          return KeyEventResult.handled;
        }
        if (e.logicalKey == LogicalKeyboardKey.enter) {
          _submit();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        backgroundColor: C.bg,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Ic.lock, size: 24, color: C.faint),
            const SizedBox(height: Sp.lg),
            Text(_wrong ? tr('Wrong PIN. Try again', 'PIN incorrecto. Prueba otra vez') : tr('Enter your PIN', 'Introduce tu PIN'),
                style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w500, color: _wrong ? C.red : C.text)),
            const SizedBox(height: Sp.xl - 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 4 || i < _pin.length; i++)
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: i < _pin.length ? C.text : C.s7),
                ),
            ]),
            const SizedBox(height: 26),
            SizedBox(
              width: 240,
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [
                  for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '<', '0', 'ok'])
                    Hover(
                      onTap: () => k == 'ok' ? _submit() : _key(k),
                      r: 999,
                      color: k == 'ok' ? C.primary : (k == '<' ? null : C.s4),
                      hoverColor: k == 'ok' ? const Color(0x14000000) : C.hover,
                      builder: (h) => Center(
                        child: k == '<'
                            ? Icon(Ic.chevronLeft, size: 20, color: h ? C.text : C.faint)
                            : k == 'ok'
                                ? const Icon(Ic.check, size: 20, color: C.onPrimary)
                                : Text(k, style: const TextStyle(fontSize: Fs.xl + 2, fontWeight: FontWeight.w500, color: C.text, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
