import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../data/app_state.dart';
import 'native/win_native.dart';
import 'ui_scale.dart';
import 'lang.dart';
import 'tokens.dart';

bool get systemGlassSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

class BackdropKind {
  const BackdropKind(this.id, this.name, this.sky);
  final String id;
  final String name;
  final int sky;
}

final skies = [
  BackdropKind('launch', tr('Liftoff', 'Despegue'), 0),
];

final textureNames = ['ASCII', tr('Dots', 'Puntos'), tr('Blocks', 'Bloques'), tr('Mesh', 'Malla'), tr('None', 'Ninguna')];

class Wallpaper extends ChangeNotifier {
  Wallpaper._();
  static final instance = Wallpaper._();

  ui.FragmentProgram? program;
  ui.FragmentProgram? skyProgram;
  ui.Image? image;
  Color? autoAccent;
  double lum = .3;
  Box? _blobs;
  bool _windowReady = false;
  bool? _appliedDark;
  String? _appliedKind;
  Timer? _poll;
  int _loadGen = 0;
  DateTime _lastMove = DateTime(0);
  final origin = ValueNotifier<Offset>(Offset.zero);
  Size screen = Size.zero;
  String? desktopPath;

  AppState get _s => AppState.instance;

  static const darkOnly = false;

  String get kind {
    if (darkOnly) return 'solid';
    final k = _s.setting<String>('backdrop', '');
    if (k.isEmpty) return 'solid';
    if (k == 'cosmos' || k == 'pastel') return 'launch';
    if ((k == 'desktop' || k == 'mica' || k == 'acrylic') && !systemGlassSupported) return 'launch';
    return k;
  }

  bool get system => kind == 'mica' || kind == 'acrylic';
  bool get desktop => kind == 'desktop';
  bool get active => kind != 'solid';
  bool get hasImage => image != null && !system;
  int get texture => _s.setting('bdTexture:$kind', const {'pastel': 2, 'cosmos': 1, 'launch': 2, 'desktop': 3, 'custom': 0}[kind] ?? 3);
  double get cell => _s.setting('bdCell:$kind', kind == 'cosmos' ? 3.0 : (kind == 'desktop' ? 4.0 : (kind == 'pastel' ? 10.0 : 7.0)));
  double get dot => _s.setting('bdDot', .9);
  double get mix => _s.setting('bdMix', 1.0);
  double get backDim => (_s.setting('bdBackDim', .12) + max(0.0, lum - .45) * .55).clamp(0.0, .9);
  double get panelDim => (_s.setting('bdPanelDim', .42) + max(0.0, lum - .35) * 1.1).clamp(0.0, .92);
  double get rawBackDim => _s.setting('bdBackDim', .12);
  double get rawPanelDim => _s.setting('bdPanelDim', .42);
  double get blur => _s.setting('bdBlur', desktop ? 16.0 : 0.0);
  bool get rootTexture => _s.setting('bdRootTexture', true);
  bool get useAutoAccent => _s.setting('accentAuto', false);
  bool get hideTitle => _s.setting('hideTitle', true);

  bool get ownTitleBar => isLinuxDesktop || (isWindowsDesktop && hideTitle);

  Future<void> init() async {
    if (systemGlassSupported) {
      try {
        await acrylic.Window.initialize();
        _windowReady = true;
      } catch (_) {}
      try {
        desktopPath = desktopWallpaperPath();
      } catch (_) {}
    }
    try {
      program = await ui.FragmentProgram.fromAsset('shaders/dither.frag');
    } catch (_) {}
    try {
      skyProgram = await ui.FragmentProgram.fromAsset('shaders/sky.frag');
    } catch (_) {}
    try {
      _blobs = await Hive.openBox('blobs');
    } catch (_) {}
    await _load();
  }

  Future<void> _load() async {
    final k = kind;
    final gen = ++_loadGen;
    _poll?.cancel();
    _poll = null;
    ui.Image? img;
    if (k == 'desktop' && desktopPath != null) {
      img = await _decodeFile(desktopPath!);
      if (gen != _loadGen) return;
      _lastMove = DateTime.now();
      _track();
      _schedule();
    } else if (k == 'custom') {
      final bytes = _blobs?.get('wallpaper');
      img = bytes is Uint8List ? await _decode(bytes) : null;
    } else {
      final sky = skies.where((x) => x.id == k).firstOrNull;
      if (sky != null) img = await renderSky(sky.sky, const Size(1920, 1200));
    }
    if (gen != _loadGen) return;
    final accent = img == null ? null : await _dominant(img);
    if (gen != _loadGen) return;
    image = img;
    autoAccent = accent;
    if (!desktop) origin.value = Offset.zero;
    notifyListeners();
  }

  void _schedule() {
    _poll?.cancel();
    final moving = DateTime.now().difference(_lastMove) < const Duration(milliseconds: 800);
    final state = WidgetsBinding.instance.lifecycleState;
    final visible = state == null || state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
    final ms = !visible ? 1000 : (moving ? 16 : 150);
    _poll = Timer(Duration(milliseconds: ms), () {
      if (!desktop) {
        _poll = null;
        return;
      }
      _track();
      _schedule();
    });
  }

  void _track() {
    try {
      final r = clientRectOnScreen();
      if (r == null) return;
      final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
      if (view == null) return;
      final dpr = view.devicePixelRatio * UiScale.value;
      final disp = view.display;
      screen = Size(disp.size.width / dpr, disp.size.height / dpr);
      final o = Offset(r.left / dpr, r.top / dpr);
      if (o != origin.value) {
        origin.value = o;
        _lastMove = DateTime.now();
      }
    } catch (_) {}
  }

  Future<ui.Image?> renderSky(int kind, Size size) async {
    final prog = skyProgram;
    if (prog == null) return null;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final sh = prog.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, kind.toDouble());
    c.drawRect(Offset.zero & size, Paint()..shader = sh);
    return rec.endRecording().toImage(size.width.round(), size.height.round());
  }

  Future<Color?> _dominant(ui.Image img) async {
    try {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      paintImage(canvas: c, rect: const Rect.fromLTWH(0, 0, 48, 30), image: img, fit: BoxFit.fill, filterQuality: FilterQuality.low);
      final small = await rec.endRecording().toImage(48, 30);
      final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) return null;
      var best = 0.0;
      var lsum = 0.0;
      var r = 0.0, g = 0.0, b = 0.0, wsum = 0.0;
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        final cr = data.getUint8(i) / 255, cg = data.getUint8(i + 1) / 255, cb = data.getUint8(i + 2) / 255;
        final mx = max(cr, max(cg, cb)), mn = min(cr, min(cg, cb));
        final sat = mx == 0 ? 0.0 : (mx - mn) / mx;
        lsum += .299 * cr + .587 * cg + .114 * cb;
        final w = pow(sat, 2) * (mx > .25 ? 1 : .1);
        if (w > best) best = w.toDouble();
        r += cr * w;
        g += cg * w;
        b += cb * w;
        wsum += w;
      }
      lum = lsum / (data.lengthInBytes / 4);
      if (wsum < .001) return null;
      final hsl = HSLColor.fromColor(Color.fromARGB(255, (r / wsum * 255).round(), (g / wsum * 255).round(), (b / wsum * 255).round()));
      return hsl.withSaturation(max(.6, hsl.saturation)).withLightness(hsl.lightness.clamp(.55, .68)).toColor();
    } catch (_) {
      return null;
    }
  }

  void applyWindow(bool dark) {
    if (!systemGlassSupported) return;
    if (hideTitle == _titleHidden && _appliedDark == dark && _appliedKind == kind) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyWindow(dark));
  }

  bool? _titleHidden;

  Future<void> prepareWindow() async {
    if (!systemGlassSupported) return;
    hideTitleBar(hideTitle);
    _titleHidden = hideTitle;
  }

  Future<void> _applyWindow(bool dark) async {
    if (_titleHidden != hideTitle) {
      hideTitleBar(hideTitle);
      _titleHidden = hideTitle;
    }
    if (!_windowReady) return;
    final k = kind;
    if (_appliedDark == dark && _appliedKind == k) return;
    _appliedDark = dark;
    _appliedKind = k;
    try {
      final effect = switch (k) {
        'mica' => acrylic.WindowEffect.mica,
        'acrylic' => acrylic.WindowEffect.acrylic,
        _ => acrylic.WindowEffect.disabled,
      };
      await acrylic.Window.setEffect(effect: effect, color: k == 'acrylic' ? (dark ? const Color(0x881D1D1D) : const Color(0x99F4F4F7)) : Colors.transparent, dark: dark);
    } catch (_) {}
  }

  Future<ui.Image?> _decode(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 2560);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  Future<ui.Image?> _decodeFile(String path) async {
    try {
      final bytes = await readFileBytes(path);
      return bytes == null ? null : _decode(bytes);
    } catch (_) {
      return null;
    }
  }

  Future<void> setKind(String k) async {
    if (k == 'solid' && kind != 'solid') _s.setSetting('backdropPrev', kind);
    _s.setSetting('backdrop', k);
    await _load();
  }

  Future<bool> setCustom(Uint8List bytes) async {
    final img = await _decode(bytes);
    if (img == null) return false;
    await _blobs?.put('wallpaper', bytes);
    _s.setSetting('backdrop', 'custom');
    await _load();
    return true;
  }

  Future<void> toggleDark() => setKind(kind == 'solid' ? _s.setting<String>('backdropPrev', 'launch') : 'solid');

  Future<void> refreshDesktop() async {
    try {
      desktopPath = desktopWallpaperPath();
    } catch (_) {}
    await _load();
  }

  void set(String key, Object value) {
    _s.setSetting(key, value);
    notifyListeners();
  }
}

Future<Uint8List?> readFileBytes(String path) async {
  if (kIsWeb) return null;
  return readNativeFile(path);
}

Size windowLogicalSize() {
  final v = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
  if (v == null) return Size.zero;
  return v.physicalSize / (v.devicePixelRatio * UiScale.value);
}

Color wpVeil(double a) => C.light ? Lt.s2.withValues(alpha: (.7 + a * .28).clamp(0.0, .96)) : Colors.black.withValues(alpha: a);

class Backdrop extends LeafRenderObjectWidget {
  const Backdrop({super.key, this.textured = false, this.extraDim = 0, this.contentFrame = false});
  final bool textured;
  final bool contentFrame;
  final double extraDim;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderBackdrop(Wallpaper.instance, textured, contentFrame ? -1 : extraDim);

  @override
  void updateRenderObject(BuildContext context, RenderBackdrop renderObject) {
    renderObject
      ..textured = textured
      ..extraDim = contentFrame ? -1 : extraDim;
  }
}

class RenderBackdrop extends RenderBox {
  RenderBackdrop(this.w, this._textured, this._extraDim);
  final Wallpaper w;
  bool _textured;
  double _extraDim;

  set textured(bool v) {
    if (v == _textured) return;
    _textured = v;
    markNeedsPaint();
  }

  set extraDim(double v) {
    if (v == _extraDim) return;
    _extraDim = v;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    w.addListener(markNeedsPaint);
    w.origin.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    w.removeListener(markNeedsPaint);
    w.origin.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  bool get isRepaintBoundary => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    final img = w.image;
    final prog = w.program;
    final canvas = context.canvas;
    final rect = offset & size;
    if (img == null || w.system) return;
    final local = localToGlobal(Offset.zero);
    final o = local + w.origin.value;
    final scr = w.desktop && w.screen != Size.zero ? w.screen : windowLogicalSize();
    final tex = _textured ? w.texture : (w.rootTexture && _extraDim >= 0 ? w.texture : 4);
    final dim = _extraDim < 0 ? (w.rawBackDim * .6 + max(0.0, w.lum - .55) * .3).clamp(0.0, .9) : (w.backDim + _extraDim).clamp(0.0, .95);
    if (prog == null) {
      canvas.save();
      canvas.clipRect(rect);
      paintImage(canvas: canvas, rect: (offset - local - w.origin.value) & scr, image: img, fit: BoxFit.cover);
      canvas.drawRect(rect, Paint()..color = (C.light ? Lt.s2 : Colors.black).withValues(alpha: dim));
      canvas.restore();
      return;
    }
    final sh = prog.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, o.dx)
      ..setFloat(3, o.dy)
      ..setFloat(4, scr.width)
      ..setFloat(5, scr.height)
      ..setFloat(6, img.width.toDouble())
      ..setFloat(7, img.height.toDouble())
      ..setFloat(8, w.cell)
      ..setFloat(9, w.dot)
      ..setFloat(10, tex == 4 ? 0 : w.mix)
      ..setFloat(11, C.light ? 0 : dim)
      ..setFloat(12, (tex == 4 ? 3 : tex).toDouble())
      ..setImageSampler(0, img);
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.drawRect(Offset.zero & size, Paint()..shader = sh);
    if (C.light) canvas.drawRect(Offset.zero & size, Paint()..color = Lt.s2.withValues(alpha: dim));
    canvas.restore();
  }
}
