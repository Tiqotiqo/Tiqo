import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/gestures.dart' show kPrimaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import '../lang.dart';
import '../ui_scale.dart';
import 'win_native.dart' show hasNativeWindow, isDesktop, isLinuxDesktop, isWindowsDesktop;

const _channel = MethodChannel('tiqo/window');

abstract final class NativeWindow {
  static Future<void> _call(String m, [Object? a, bool mac = false]) async {
    if (!hasNativeWindow && !(mac && isDesktop)) return;
    try {
      await _channel.invokeMethod(m, a);
    } catch (_) {}
  }

  static void drag() => _call('drag');
  static void minimize() => _call('minimize');
  static void toggleMaximize() => _call('maximize');
  static void close() => _call('close');

  static void keepInTray(bool on) => _call('background', on);

  static void sendLabels() => _call('labels', {
        'open': tr('Open Tiqotiqo', 'Abrir Tiqotiqo'),
        'add': tr('Quick add', 'Apuntar algo'),
        'quit': tr('Quit', 'Salir'),
        'done': tr('Done', 'Hecho'),
        'snooze': tr('Snooze 15 min', 'Posponer 15 min'),
        'hintTitle': tr('Tiqotiqo is still in the tray', 'Tiqotiqo sigue en la bandeja'),
        'hintBody': tr('Reminders will keep coming. To quit, right-click the tray icon and choose Quit.', 'Los avisos seguirán saltando. Para salir: clic derecho en el icono de la bandeja y Salir.'),
      });

  static bool? _light;

  static void look({required bool light, required Color color}) {
    if (_light == light) return;
    _light = light;
    _call('look', {'light': light, 'color': '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}'}, true);
  }

  static bool? _still;

  static void still(bool on) {
    if (_still == on) return;
    _still = on;
    if (isLinuxDesktop) _call('still', on, true);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      const MethodChannel('tiqo/look').invokeMethod<void>('still', on).catchError((_) {});
    }
  }

  static final corner = ValueNotifier<double>(0);

  static Future<void> askCorner() async {
    if (!isLinuxDesktop) return;
    try {
      corner.value = await _channel.invokeMethod<double>('corners') ?? 0;
    } catch (_) {}
  }

  static void quit() => _call('quit');

  static void notify(String title, String body, {String? key, bool actions = false}) =>
      _call('notify', {'title': title, 'body': body, if (key != null) 'key': key, 'actions': actions});

  static void withdraw(String key) => _call('unnotify', key);

  static VoidCallback? onCapture;

  static void onNotification(void Function(String? key, String action) handler) {
    if (!isDesktop) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'notifyClick') {
        final a = call.arguments;
        handler(a is Map ? a['key'] as String? : null, a is Map ? (a['action'] as String? ?? 'open') : 'open');
      }
      if (call.method == 'capture') onCapture?.call();
      if (call.method == 'corners') corner.value = (call.arguments as num?)?.toDouble() ?? 0;
      return null;
    });
  }

  static Future<bool> autostart([bool? on]) async {
    if (!hasNativeWindow) return false;
    try {
      return await _channel.invokeMethod<bool>('autostart', on) ?? false;
    } catch (_) {
      return false;
    }
  }
}

class WindowDragListener extends StatelessWidget {
  const WindowDragListener({super.key, required this.child});
  final Widget child;
  static DateTime _last = DateTime(0);

  @override
  Widget build(BuildContext context) {
    if (!hasNativeWindow) return child;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (e.buttons != kPrimaryMouseButton) return;
        final now = DateTime.now();
        if (now.difference(_last) < const Duration(milliseconds: 400)) {
          _last = DateTime(0);
          NativeWindow.toggleMaximize();
          return;
        }
        _last = now;
        NativeWindow.drag();
      },
      child: child,
    );
  }
}

class DragZone extends StatefulWidget {
  const DragZone({super.key, this.child = const SizedBox.expand()});
  final Widget child;

  @override
  State<DragZone> createState() => _DragZoneState();
}

class _DragZoneState extends State<DragZone> {
  static final _all = <_DragZoneState>{};
  static bool _hooked = false;
  static List<int> _sent = const [];
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    if (!isWindowsDesktop) return;
    _all.add(this);
    if (!_hooked) {
      _hooked = true;
      SchedulerBinding.instance.addPersistentFrameCallback((_) => SchedulerBinding.instance.addPostFrameCallback((_) => _sync()));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    _all.remove(this);
    super.dispose();
  }

  static void _sync() {
    final out = <int>[];
    for (final z in _all) {
      if (!z.mounted) continue;
      if (z._route != null && !z._route!.isCurrent) continue;
      final box = z.context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) continue;
      final dpr = View.of(z.context).devicePixelRatio * UiScale.value;
      final o = box.localToGlobal(Offset.zero) * dpr;
      final w = box.size.width * dpr, h = box.size.height * dpr;
      if (w < 1 || h < 1) continue;
      out.addAll([o.dx.round(), o.dy.round(), w.round(), h.round()]);
    }
    if (_same(out, _sent)) return;
    _sent = out;
    NativeWindow._call('zones', Int32List.fromList(out));
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => isWindowsDesktop || !hasNativeWindow ? widget.child : WindowDragListener(child: widget.child);
}

class WindowCorners extends StatelessWidget {
  const WindowCorners({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => !isLinuxDesktop
      ? child
      : Stack(fit: StackFit.expand, textDirection: TextDirection.ltr, children: [
          child,
          IgnorePointer(
            child: RepaintBoundary(
              child: ValueListenableBuilder(
                valueListenable: NativeWindow.corner,
                builder: (_, r, _) => r <= 0 ? const SizedBox.expand() : CustomPaint(size: Size.infinite, willChange: true, painter: CornerCut(r / UiScale.value)),
              ),
            ),
          ),
        ]);
}

class CornerCut extends CustomPainter {
  const CornerCut(this.r);
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..blendMode = BlendMode.dstOut
      ..isAntiAlias = true;
    for (final (x, y, sx, sy) in [(0.0, 0.0, 1.0, 1.0), (size.width, 0.0, -1.0, 1.0), (0.0, size.height, 1.0, -1.0), (size.width, size.height, -1.0, -1.0)]) {
      canvas.drawPath(
        Path()
          ..moveTo(x - sx, y - sy)
          ..lineTo(x + sx * r, y - sy)
          ..lineTo(x + sx * r, y)
          ..arcToPoint(Offset(x, y + sy * r), radius: Radius.circular(r), clockwise: sx * sy < 0)
          ..lineTo(x - sx, y + sy * r)
          ..close(),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(CornerCut o) => o.r != r;
}
