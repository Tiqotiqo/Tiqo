import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/app_state.dart';
import '../tokens.dart';
import '../wallpaper.dart';
import 'win_native.dart' show isLinuxDesktop;

enum GlassMode { solid, soft, clear }

abstract final class WindowGlass {
  static const _channel = MethodChannel('tiqo/window');

  static final supported = ValueNotifier<bool>(false);

  static GlassMode _mode = GlassMode.solid;
  static GlassMode get mode => _mode;
  static bool get on => _mode != GlassMode.solid;

  static double get frame => _mode == GlassMode.clear ? (C.light ? .52 : .34) : .68;
  static double get card => _mode == GlassMode.clear ? (C.light ? .66 : .56) : .82;

  static GlassMode get _saved => GlassMode.values.asNameMap()[AppState.instance.setting<String>('windowGlass', 'solid')] ?? GlassMode.solid;

  static Future<void> init() async {
    if (!isLinuxDesktop) return;
    final want = _saved;
    final ask = _tell(want != GlassMode.solid);
    if (want == GlassMode.solid) {
      ask.then((ok) => supported.value = ok);
      return;
    }
    supported.value = await ask;
    if (supported.value) _use(want);
  }

  static Future<void> set(GlassMode m) async {
    if (m == _mode || !supported.value) return;
    AppState.instance.setSettingQuiet('windowGlass', m.name);
    if (m != GlassMode.solid && !await _tell(true)) return;
    _use(m);
    _repaint();
    Wallpaper.instance.set('windowGlass', m.name);
    if (m == GlassMode.solid) WidgetsBinding.instance.addPostFrameCallback((_) => _tell(false));
  }

  static void _use(GlassMode m) {
    _mode = m;
    C.clear = m == GlassMode.clear;
  }

  static Future<bool> _tell(bool on) async {
    try {
      return await _channel.invokeMethod<bool>('glass', on) ?? false;
    } catch (_) {
      return false;
    }
  }

  static void _repaint() {
    void visit(Element e) {
      e.markNeedsBuild();
      if (e is RenderObjectElement) e.renderObject.markNeedsPaint();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}
