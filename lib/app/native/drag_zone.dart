import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'win_native.dart' show isWindowsDesktop;

const _channel = MethodChannel('tiqo/window');

abstract final class NativeWindow {
  static Future<void> _call(String m, [Object? a]) async {
    if (!isWindowsDesktop) return;
    try {
      await _channel.invokeMethod(m, a);
    } catch (_) {}
  }

  static void drag() => _call('drag');
  static void minimize() => _call('minimize');
  static void toggleMaximize() => _call('maximize');
  static void close() => _call('close');

  static void keepInTray(bool on) => _call('background', on);

  static void quit() => _call('quit');

  static void notify(String title, String body) => _call('notify', {'title': title, 'body': body});

  static Future<bool> autostart([bool? on]) async {
    if (!isWindowsDesktop) return false;
    try {
      return await _channel.invokeMethod<bool>('autostart', on) ?? false;
    } catch (_) {
      return false;
    }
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
      final dpr = View.of(z.context).devicePixelRatio;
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
  Widget build(BuildContext context) => widget.child;
}
