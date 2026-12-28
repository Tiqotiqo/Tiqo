import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/app_state.dart';
import '../tokens.dart';
import '../veil_map.dart';
import '../wallpaper.dart';
import 'drag_zone.dart' show NativeWindow;
import 'win_native.dart' show isLinuxDesktop;

enum GlassMode { solid, soft, clear }

abstract final class WindowGlass {
  static const _channel = MethodChannel('tiqo/window');

  static final supported = ValueNotifier<bool>(false);

  static GlassMode _mode = GlassMode.solid;
  static GlassMode get mode => _mode;
  static bool get on => _mode != GlassMode.solid;

  static double get frame => _least(C.bg);
  static double get card => _least(C.s1);

  static double _least(Color veil) {
    final a = veilOver(C.light ? const Color(0xFF000000) : const Color(0xFFFFFFFF), veil, _mode == GlassMode.clear ? (C.light ? .68 : .34) : (C.light ? .89 : .165), light: C.light);
    return (a + .01).clamp(0.0, .97);
  }

  static GlassMode get _saved => GlassMode.values.asNameMap()[AppState.instance.setting<String>('windowGlass', 'solid')] ?? GlassMode.solid;

  static Future<void> init() async {
    if (!isLinuxDesktop) return;
    NativeWindow.askCorner();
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
    repaint();
    Wallpaper.instance.set('windowGlass', m.name);
    if (m == GlassMode.solid) WidgetsBinding.instance.addPostFrameCallback((_) => _tell(false));
  }

  static void _use(GlassMode m) {
    _mode = m;
    tones();
  }

  static void tones() {
    final clear = _mode == GlassMode.clear || (_mode == GlassMode.solid && Wallpaper.instance.bright), over = _mode == GlassMode.soft || (!clear && Wallpaper.instance.active);
    if (clear == C.clear && over == C.over) return;
    C.clear = clear;
    C.over = over;
    repaint();
  }

  static Future<bool> _tell(bool on) async {
    try {
      return await _channel.invokeMethod<bool>('glass', on) ?? false;
    } catch (_) {
      return false;
    }
  }

  static void repaint() {
    void visit(Element e) {
      e.markNeedsBuild();
      if (e is RenderObjectElement) e.renderObject.markNeedsPaint();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}
