import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../data/app_state.dart';

/// Escala de toda la interfaz. Va en la raíz (vista y punteros) y no en un Transform, para que menús,
/// capas y arrastres sigan hablando las mismas coordenadas.
mixin UiScaleBinding on GestureBinding, RendererBinding {
  bool _main(int viewId) => viewId == (platformDispatcher.implicitView?.viewId ?? viewId);

  @override
  void initInstances() {
    super.initInstances();
    UiScale._binding = this;
  }

  @override
  ViewConfiguration createViewConfigurationFor(RenderView renderView) {
    final base = super.createViewConfigurationFor(renderView);
    final k = UiScale.value;
    if (k == 1 || !_main(renderView.flutterView.viewId)) return base;
    return ViewConfiguration(
      physicalConstraints: base.physicalConstraints,
      logicalConstraints: base.logicalConstraints / k,
      devicePixelRatio: base.devicePixelRatio * k,
    );
  }

  @override
  void handlePointerEvent(PointerEvent event) {
    final k = UiScale.value;
    super.handlePointerEvent(k == 1 || !_main(event.viewId) ? event : event.copyWith(position: event.position / k, delta: event.delta / k));
  }

  void _rescale() => handleMetricsChanged();
}

class TiqoBinding extends WidgetsFlutterBinding with UiScaleBinding {
  static WidgetsBinding ensureInitialized() {
    if (UiScale._binding == null) TiqoBinding();
    return WidgetsBinding.instance;
  }
}

abstract final class UiScale {
  static const steps = [.85, .9, 1.0, 1.1, 1.2, 1.3];

  static UiScaleBinding? _binding;
  static bool get supported => _binding != null;

  static double _value = 1;
  static double get value => _value;

  static double read(AppState s) => supported ? s.setting<num>('uiScale', 1.0).toDouble().clamp(steps.first, steps.last) : 1.0;

  static void apply(double v) {
    final k = v.clamp(steps.first, steps.last).toDouble();
    if (_binding == null || k == _value) return;
    _value = k;
    _binding!._rescale();
  }

  static void set(AppState s, double v) {
    apply(v);
    s.setSetting('uiScale', v);
  }

  /// El escalón siguiente a [v] en la dirección [dir].
  static double next(double v, int dir) {
    if (dir > 0) return steps.firstWhere((x) => x > v + .001, orElse: () => steps.last);
    return steps.lastWhere((x) => x < v - .001, orElse: () => steps.first);
  }

  static MediaQueryData media(MediaQueryData d) {
    final k = _value;
    if (k == 1) return d;
    return d.copyWith(
      size: d.size / k,
      devicePixelRatio: d.devicePixelRatio * k,
      padding: d.padding / k,
      viewPadding: d.viewPadding / k,
      viewInsets: d.viewInsets / k,
      systemGestureInsets: d.systemGestureInsets / k,
    );
  }
}
