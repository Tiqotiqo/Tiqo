import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_acrylic/flutter_acrylic.dart' as acrylic;
import 'package:hive_ce_flutter/hive_flutter.dart';

import '../data/app_state.dart';
import 'native/plasma.dart';
import 'native/glass.dart';
import 'native/win_native.dart';
import 'ui_scale.dart';
import 'lang.dart';
import 'tokens.dart';
import 'veil_map.dart';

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

class Painting {
  const Painting(this.id, this.name, this.author);
  final String id;
  final String name;
  final String author;
  String get kind => 'art:$id';
  String get asset => 'assets/art/$id.webp';
}

List<Painting> get paintings => [
      Painting('starrking', tr('Yosemite', 'Yosemite'), 'Bierstadt'),
      Painting('judith', tr('Point Judith', 'Point Judith'), 'Heade'),
      Painting('winter', tr('A Winter Sky', 'Cielo de invierno'), 'Inness'),
      Painting('alps', tr('The Alps', 'Los Alpes'), 'Courbet'),
      Painting('trouville', tr('Trouville', 'Trouville'), 'Boudin'),
      Painting('seinebank', tr('The Seine', 'El Sena'), 'Jongkind'),
      Painting('pond', tr('The Pond', 'El estanque'), 'Corot'),
      Painting('newport', tr('Newport', 'Newport'), 'Kensett'),
    ];

class Wallpaper extends ChangeNotifier {
  Wallpaper._();
  static final instance = Wallpaper._();

  ui.FragmentProgram? skyProgram;
  ui.Image? image;
  Color? autoAccent;
  double lum = .3;
  ui.Image? _soft;
  VeilMap? _map, _softMap;
  StreamSubscription<void>? _plasma;
  Timer? _settle;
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

  bool _lost = false;

  String get kind {
    if (_lost) return 'solid';
    final k = _s.setting<String>('backdrop', '');
    if (k.isEmpty) return 'solid';
    if (k == 'cosmos' || k == 'pastel') return 'launch';
    if ((k == 'desktop' || k == 'mica' || k == 'acrylic') && !systemGlassSupported && !(k == 'desktop' && desktopPath != null)) return 'launch';
    if (k.startsWith('art:') && !paintings.any((p) => p.kind == k)) return 'solid';
    return k;
  }

  bool get system => WindowGlass.on || kind == 'mica' || kind == 'acrylic';
  bool get desktop => kind == 'desktop';
  bool get active => WindowGlass.on || kind != 'solid';

  bool get picture => active && !system;
  double get show => _s.setting('bdShow', .5);
  double get soft => _s.setting('bdSoft', 4.0);
  ui.Image? get shown => soft > 0 ? _soft ?? image : image;
  bool get hasImage => image != null && !system;

  double get panelDim => veilNeed(panel: true)?.reduce(max) ?? .42;

  VeilMap? get map => shown == _soft ? _softMap : _map;

  List<double>? veilNeed({required bool panel}) => map?.need(
        veil: C.light ? Lt.s2 : Dk.bg,
        limit: veilLimit(light: C.light, panel: panel, show: show),
        light: C.light,
        least: .08,
      );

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
    } else if (isLinuxDesktop) {
      desktopPath = plasmaWallpaper();
    }
    if (active) {
      await _tools();
      await _load();
    }
  }

  Future<void>? _toolsReady;

  Future<void> _tools() => _toolsReady ??= Zone.root.run<Future<void>>(() => Future.wait([
        ui.FragmentProgram.fromAsset('shaders/sky.frag').then<void>((p) => skyProgram = p).catchError((_) {}),
        Hive.openBox('blobs').then<void>((b) => _blobs = b).catchError((_) {}),
      ]));

  Future<void> _load() async {
    if (active) await _tools();
    _lost = false;
    _follow();
    final k = kind;
    final gen = ++_loadGen;
    _poll?.cancel();
    _poll = null;
    ui.Image? img;
    if (k == 'desktop' && desktopPath != null) {
      img = await _decodeFile(desktopPath!);
      if (gen != _loadGen) return;
      if (systemGlassSupported) {
        _lastMove = DateTime.now();
        _track();
        _schedule();
      }
    } else if (k.startsWith('art:')) {
      try {
        final b = await rootBundle.load(paintings.firstWhere((p) => p.kind == k).asset);
        img = await _decode(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      } catch (_) {}
    } else if (k == 'custom') {
      final bytes = _blobs?.get('wallpaper');
      img = bytes is Uint8List ? await _decode(bytes) : null;
    } else {
      final sky = skies.where((x) => x.id == k).firstOrNull;
      if (sky != null) img = await renderSky(sky.sky, const Size(1920, 1200));
    }
    if (gen != _loadGen) return;
    final seen = img ?? (system && desktopPath != null ? await _decodeFile(desktopPath!, width: 320) : null);
    if (gen != _loadGen) return;
    final accent = seen == null ? null : await _dominant(seen);
    final map = img == null ? null : await VeilMap.of(img);
    final v = soft;
    final softened = img == null || v <= 0 ? null : await _blurred(img, v);
    if (gen != _loadGen) return;
    _lost = img == null && !WindowGlass.on && k != 'solid' && k != 'mica' && k != 'acrylic';
    image = img;
    autoAccent = accent;
    _lend();
    _map = map;
    _keepSoft(softened, v);
    WindowGlass.tones();
    unawaited(_soften());
    if (!desktop) origin.value = Offset.zero;
    notifyListeners();
  }

  void _lend() => _s.liveAccent = active && useAutoAccent ? autoAccent : null;

  void _follow() {
    if (!(kind == 'desktop' || WindowGlass.on) || systemGlassSupported) {
      _plasma?.cancel();
      _plasma = null;
      _settle?.cancel();
      return;
    }
    _plasma ??= plasmaChanges().listen((_) {
      _settle?.cancel();
      _settle = Timer(const Duration(milliseconds: 600), () {
        final p = plasmaWallpaper();
        if (p == null || p == desktopPath) return;
        desktopPath = p;
        _load();
      });
    }, onError: (_) {});
  }

  bool _softening = false;
  double? _softFor;

  void _keepSoft((ui.Image, VeilMap?)? to, double v) {
    final old = _soft;
    _soft = to?.$1;
    _softMap = to?.$2;
    _softFor = v;
    old?.dispose();
  }

  static Future<(ui.Image, VeilMap?)?> _blurred(ui.Image img, double v) async {
    try {
      final k = min(1.0, 960 / img.width);
      final size = Size(img.width * k, img.height * k);
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImageRect(
        img,
        Offset.zero & Size(img.width.toDouble(), img.height.toDouble()),
        Offset.zero & size,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ui.ImageFilter.blur(sigmaX: v * .6, sigmaY: v * .6, tileMode: TileMode.clamp),
      );
      final pic = rec.endRecording();
      final out = await pic.toImage(size.width.round(), size.height.round());
      pic.dispose();
      return (out, await VeilMap.of(out));
    } catch (_) {
      return null;
    }
  }

  Future<void> _soften() async {
    if (_softening) return;
    _softening = true;
    try {
      while (soft > 0 && image != null && (_soft == null || _softFor != soft)) {
        final img = image!, v = soft;
        final to = await _blurred(img, v);
        if (to == null) return;
        if (img != image) {
          to.$1.dispose();
          continue;
        }
        _keepSoft(to, v);
        notifyListeners();
      }
    } finally {
      _softening = false;
    }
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
    await _tools();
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
      const w = 96, h = 60;
      final rec = ui.PictureRecorder();
      paintImage(canvas: Canvas(rec), rect: Rect.fromLTWH(0, 0, w * 1.0, h * 1.0), image: img, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
      final pic = rec.endRecording();
      final small = await pic.toImage(w, h);
      pic.dispose();
      final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      small.dispose();
      if (data == null) return null;
      final px = data.buffer.asUint8List();
      var sum = 0.0;
      for (var i = 0; i < px.length; i += 4) {
        sum += (.299 * px[i] + .587 * px[i + 1] + .114 * px[i + 2]) / 255;
      }
      lum = sum / (px.length / 4);
      return accentOf(px);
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
      await acrylic.Window.setEffect(effect: effect, color: k == 'acrylic' ? (dark ? const Color(0x881F1E1C) : const Color(0x99F6F5F2)) : Colors.transparent, dark: dark);
    } catch (_) {}
  }

  Future<ui.Image?> _decode(Uint8List bytes, {int width = 2560}) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: width, allowUpscaling: false);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }

  Future<ui.Image?> _decodeFile(String path, {int width = 2560}) async {
    try {
      final bytes = await readFileBytes(path);
      return bytes == null ? null : _decode(bytes, width: width);
    } catch (_) {
      return null;
    }
  }

  Future<void> setKind(String k) async {
    if (k != 'solid' && WindowGlass.on) await WindowGlass.set(GlassMode.solid);
    if (k == 'solid' && kind != 'solid') _s.setSetting('backdropPrev', kind);
    _s.setSetting('backdrop', k);
    await _load();
  }

  bool get hasCustom => _blobs?.containsKey('wallpaper') ?? false;

  Future<bool> setCustom(Uint8List bytes) async {
    final img = await _decode(bytes);
    if (img == null) return false;
    img.dispose();
    await _tools();
    await _blobs?.put('wallpaper', bytes);
    await WindowGlass.set(GlassMode.solid);
    _s.setSetting('backdrop', 'custom');
    await _load();
    return true;
  }

  Future<void> toggleDark() => setKind(kind == 'solid' ? _s.setting<String>('backdropPrev', 'launch') : 'solid');

  Future<void> refreshDesktop() async {
    try {
      desktopPath = isLinuxDesktop ? plasmaWallpaper() : desktopWallpaperPath();
    } catch (_) {}
    await _load();
  }

  void paint(Canvas canvas, Rect clip, Rect place, {required bool panel}) {
    final img = shown;
    if (img == null) return;
    canvas.save();
    canvas.clipRect(clip);
    paintImage(canvas: canvas, rect: place, image: img, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    final need = veilNeed(panel: panel);
    if (need != null) map!.paint(canvas, coverBox(place, img.width.toDouble(), img.height.toDouble()), need, C.light ? Lt.s2 : Dk.bg);
    canvas.restore();
  }

  void set(String key, Object value) {
    _s.setSetting(key, value);
    if (key == 'bdSoft') unawaited(_soften());
    if (key == 'accentAuto') _lend();
    if (key == 'windowGlass') unawaited(_load());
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

class Backdrop extends LeafRenderObjectWidget {
  const Backdrop({super.key, this.panel = false});

  final bool panel;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderBackdrop(Wallpaper.instance, panel);

  @override
  void updateRenderObject(BuildContext context, RenderBackdrop renderObject) => renderObject.panel = panel;
}

class RenderBackdrop extends RenderBox {
  RenderBackdrop(this.w, this._panel);
  final Wallpaper w;
  bool _panel;

  set panel(bool v) {
    if (v == _panel) return;
    _panel = v;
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
    if (!w.hasImage) return;
    final scr = w.desktop && w.screen != Size.zero ? w.screen : windowLogicalSize();
    w.paint(context.canvas, offset & size, (offset - localToGlobal(Offset.zero) - w.origin.value) & scr, panel: _panel);
  }
}
