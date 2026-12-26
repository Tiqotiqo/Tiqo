import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/app_state.dart';
import 'tokens.dart';

enum LookMode { system, light, dark }

class Look with WidgetsBindingObserver {
  Look._();
  static final instance = Look._();

  static LookMode get mode => LookMode.values.asNameMap()[AppState.instance.setting<String>('look', 'dark')] ?? LookMode.dark;

  static bool get wantsLight => switch (mode) {
        LookMode.light => true,
        LookMode.dark => false,
        LookMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.light,
      };

  static Skin get wantsSkin => skinOf(AppState.instance.setting<String?>('skin', null));

  bool _on = false;

  void start() {
    if (!_on) {
      _on = true;
      WidgetsBinding.instance.addObserver(this);
      C.light = wantsLight;
      C.skin = wantsSkin;
      _tellAndroid();
    } else if (C.light != wantsLight || C.skin != wantsSkin) {
      WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
    }
  }

  static void Function(VoidCallback change)? cover;

  static const _android = MethodChannel('tiqo/look');

  static void _tellAndroid() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    _android.invokeMethod<void>('set', mode.name).catchError((_) {});
  }

  static void set(LookMode m) {
    AppState.instance.setSettingQuiet('look', m.name);
    refresh();
    AppState.instance.setSetting('look', m.name);
    _tellAndroid();
  }

  static void setSkin(Skin k) {
    AppState.instance.setSettingQuiet('skin', k.id);
    refresh();
    AppState.instance.setSetting('skin', k.id);
  }

  static void flip() => set(C.light ? LookMode.dark : LookMode.light);

  static void refresh() {
    final light = wantsLight;
    if (C.light == light && C.skin == wantsSkin) return;
    void change() => _repaint(light);
    cover == null ? change() : cover!(change);
  }

  static bool turning = false;

  static void _repaint(bool light) {
    C.light = light;
    C.skin = wantsSkin;
    turning = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => turning = false);
    void visit(Element e) {
      e.markNeedsBuild();
      if (e is RenderObjectElement) e.renderObject.markNeedsPaint();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  @override
  void didChangePlatformBrightness() => refresh();
}
