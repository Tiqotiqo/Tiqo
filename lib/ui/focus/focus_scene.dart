import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../../app/lang.dart';
import '../../app/float_room.dart';
import '../../app/tokens.dart';
import '../../app/veil_map.dart';
import '../../app/wallpaper.dart' show coverPixels;
import '../../data/app_state.dart';
import 'focus_view.dart' show FocusController;

class FocusPainting {
  const FocusPainting(this.id, this.name, this.title, this.author, this.year, this.museum, this.focus, this.ratio);
  final String id, name, title, author, year, museum;
  final Offset focus;

  final double ratio;
  String get asset => 'assets/focus/$id.webp';

  String get large => 'assets/focus4k/$id.webp';
  String get move => 'assets/focus/${id}_move.webp';
}

const _nga = 'National Gallery of Art, Washington';

List<FocusPainting> get focusPaintings => [
      FocusPainting('moonlight', tr('Moonlight', 'Claro de luna'), 'Moonlight', 'Claude-Joseph Vernet', '1772', _nga, const Offset(.5, .62), 1.445),
      FocusPainting('wheat', tr('Wheat field', 'Trigal'), 'Wheat Field with Cypresses', 'Vincent van Gogh', '1889', 'The Metropolitan Museum of Art, New York', const Offset(.72, .45), 1.259),
      FocusPainting('river', tr('River of light', 'Río de luz'), 'El Rio de Luz (The River of Light)', 'Frederic Edwin Church', '1877', _nga, const Offset(.68, .5), 1.558),
      FocusPainting('footbridge', tr('Water lilies', 'Nenúfares'), 'The Japanese Footbridge', 'Claude Monet', '1899', _nga, const Offset(.5, .4), 1.244),
      FocusPainting('seine', tr('The Seine', 'El Sena'), 'The Seine at Giverny', 'Claude Monet', '1897', _nga, const Offset(.7, .5), 1.242),
      FocusPainting('keelmen', tr('Harbor', 'Puerto'), 'Keelmen Heaving in Coals by Moonlight', 'J. M. W. Turner', '1835', _nga, const Offset(.42, .5), 1.352),
      FocusPainting('bridge', tr('Fog', 'Niebla'), 'Waterloo Bridge, London, at Sunset', 'Claude Monet', '1904', _nga, const Offset(.4, .55), 1.427),
      FocusPainting('sea', tr('Open sea', 'Mar bravo'), 'The Much Resounding Sea', 'Thomas Moran', '1884', _nga, const Offset(.36, .5), 2.554),
    ];

const _before = {
  'night_city': 'bridge',
  'street_lamp': 'moonlight',
  'lantern_tree': 'keelmen',
  'frog_pond': 'footbridge',
  'valley_river': 'river',
  'forest_cabin': 'moonlight',
  'desk/cabin_rain': 'moonlight',
  'desk/fireplace_room': 'keelmen',
  'desk/girl_study': 'seine',
  'desk/cat_fireplace': 'wheat',
};

String focusSceneNow(String k) => _before[k] ?? k;

FocusPainting? focusPainting(String k) => focusPaintings.where((p) => p.id == k).firstOrNull;

Rect sceneBox(Size size, double w, double h, Offset focus) {
  final k = max(size.width / w, size.height / h);
  final bw = w * k, bh = h * k;
  return Rect.fromLTWH(
    (size.width / 2 - focus.dx * bw).clamp(min(0.0, size.width - bw), 0.0),
    (size.height / 2 - focus.dy * bh).clamp(min(0.0, size.height - bh), 0.0),
    bw,
    bh,
  );
}

class SceneClock extends ChangeNotifier {
  SceneClock._();
  static final instance = SceneClock._();
  static const _step = 1 / 30;

  final _want = <Object>{};
  Timer? _timer;
  double time = 0, _speed = 0;

  @visibleForTesting
  bool get ticking => _timer != null;

  void want(Object who, bool on) {
    on ? _want.add(who) : _want.remove(who);
    if (_want.isNotEmpty) _timer ??= Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
  }

  void drop(Object who) {
    _want.remove(who);
    if (_want.isEmpty && !hasListeners) _halt();
  }

  void _halt() {
    _timer?.cancel();
    _timer = null;
    _speed = 0;
  }

  void _tick() {
    _speed = (_speed + (_want.isEmpty ? -_step : _step) / 1.4).clamp(0.0, 1.0);
    if (_speed == 0) return _halt();
    time += _step * _speed;
    notifyListeners();
  }
}

class LivingPainting extends StatefulWidget {
  const LivingPainting({super.key, required this.painting});
  final FocusPainting painting;

  @override
  State<LivingPainting> createState() => _LivingPaintingState();
}

class _LivingPaintingState extends State<LivingPainting> {
  static ui.FragmentProgram? _program;

  final _clock = SceneClock.instance;
  ui.FragmentShader? _shader;
  ImageInfo? _art, _move;
  final _streams = <(ImageStream, ImageStreamListener)>[];
  late final AppLifecycleListener _life;
  bool _seen = true, _hello = true;
  Timer? _bye;

  @override
  void initState() {
    super.initState();
    final now = WidgetsBinding.instance.lifecycleState;
    _seen = now == null || now == AppLifecycleState.resumed || now == AppLifecycleState.inactive;
    _life = AppLifecycleListener(onStateChange: (x) {
      final seen = x == AppLifecycleState.resumed || x == AppLifecycleState.inactive;
      if (seen == _seen) return;
      setState(() => _seen = seen);
      if (!seen) _clock.want(this, false);
    });
    _bye = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _hello = false);
    });
    _start();
  }

  Future<void> _start() async {
    try {
      final p = _program ??= await ui.FragmentProgram.fromAsset('shaders/painting.frag');
      if (mounted) setState(() => _shader = p.fragmentShader());
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_streams.isNotEmpty) return;
    void load(ImageProvider img, void Function(ImageInfo) set) {
      final s = img.resolve(createLocalImageConfiguration(context));
      final l = ImageStreamListener((i, _) {
        if (mounted) setState(() => set(i));
      }, onError: (_, _) {});
      s.addListener(l);
      _streams.add((s, l));
    }

    load(sceneImage(widget.painting), (i) {
      _art?.dispose();
      _art = i;
    });
    load(AssetImage(widget.painting.move), (i) {
      _move?.dispose();
      _move = i;
    });
  }

  @override
  void dispose() {
    for (final (s, l) in _streams) {
      s.removeListener(l);
    }
    _bye?.cancel();
    _life.dispose();
    _art?.dispose();
    _move?.dispose();
    _shader?.dispose();
    _clock.drop(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = context.select<AppState, bool>((s) => s.reduceMotion);
    final (running, started) = context.select<FocusController, (bool, bool)>((f) => (f.running, f.elapsed > 0));
    if (running) _hello = false;
    final art = _art, move = _move, shader = _shader;
    final ready = art != null && move != null && shader != null;
    _clock.want(this, ready && !still && _seen && TickerMode.valuesOf(context).enabled && (running || (_hello && !started)));
    if (art == null) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _LivingPainter(art.image, move?.image, shader, _clock, widget.painting.focus)),
    );
  }
}

ImageProvider sceneImage(FocusPainting p) => ResizeImage(AssetImage(_desk ? p.large : p.asset), width: coverPixels(p.ratio), policy: ResizeImagePolicy.fit);

bool get _desk => const {TargetPlatform.linux, TargetPlatform.windows, TargetPlatform.macOS}.contains(defaultTargetPlatform);

class _LivingPainter extends CustomPainter {
  _LivingPainter(this.art, this.move, this.shader, this.clock, this.focus) : super(repaint: clock);
  final ui.Image art;
  final ui.Image? move;
  final ui.FragmentShader? shader;
  final SceneClock clock;
  final Offset focus;

  @override
  void paint(Canvas canvas, Size size) {
    final m = move, sh = shader;
    final box = sceneBox(size, art.width * 1.0, art.height * 1.0, focus);
    canvas.clipRect(Offset.zero & size);
    if (m == null || sh == null) {
      return canvas.drawImageRect(art, Offset.zero & Size(art.width * 1.0, art.height * 1.0), box, Paint()..filterQuality = FilterQuality.medium);
    }
    sh
      ..setFloat(0, box.left)
      ..setFloat(1, box.top)
      ..setFloat(2, box.width)
      ..setFloat(3, box.height)
      ..setFloat(4, clock.time)
      ..setFloat(5, m.width * 1.0)
      ..setFloat(6, m.height * 1.0)
      ..setImageSampler(0, art, filterQuality: FilterQuality.medium)
      ..setImageSampler(1, m, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = sh);
  }

  @override
  bool shouldRepaint(_LivingPainter o) => o.art != art || o.move != move || o.shader != shader || o.focus != focus;
}

class SceneScope extends StatefulWidget {
  const SceneScope({super.key, required this.image, required this.focus, required this.dim, required this.child});
  final ImageProvider? image;
  final Offset focus;
  final double dim;
  final Widget child;

  static SceneLight? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_SceneInherited>()?.light;

  @override
  State<SceneScope> createState() => _SceneScopeState();
}

class SceneLight {
  const SceneLight._(this._box, this._shades, this.image, this.map, this.w, this.h, this.focus, this.dim, this.ready);
  final BuildContext _box;
  final _Shades _shades;
  final ImageProvider image;
  final VeilMap? map;
  final double w, h, dim;
  final Offset focus;
  final bool ready;

  RenderBox? get box => _box.mounted ? _box.findRenderObject() as RenderBox? : null;

  double get _k => ((dim - .1) / .8).clamp(0.0, 1.0);

  double get least => .6 * _k * _k * _k;

  double veil(Size size, double up) {
    if (!ready) return least;
    var need = least;
    for (final r in _shades.at.values) {
      if (r.width > 2 && r.height > 2) need = max(need, _under(r.translate(0, up), size));
    }
    return need;
  }

  double _under(Rect r, Size size) {
    const limit = .56;
    final m = map;
    if (m == null) return veilOver(Colors.white, Colors.black, limit, light: false);
    final at = sceneBox(size, w, h, focus);
    int cell(double v, double from, double len, int n) => ((v - from) / len * n).floor().clamp(0, n - 1);
    final x0 = cell(r.left, at.left, at.width, VeilMap.cols), x1 = cell(r.right, at.left, at.width, VeilMap.cols);
    final y0 = cell(r.top, at.top, at.height, VeilMap.rows), y1 = cell(r.bottom, at.top, at.height, VeilMap.rows);
    final needs = [
      for (var y = y0; y <= y1; y++)
        for (var x = x0; x <= x1; x++) veilOver(m.high[y * VeilMap.cols + x], Colors.black, limit, light: false),
    ]..sort();
    return needs[((needs.length - 1) * .9).ceil()];
  }

  bool same(SceneLight o) => o.image == image && o.map == map && o.focus == focus && o.dim == dim && o.ready == ready;
}

class _SceneInherited extends InheritedWidget {
  const _SceneInherited({required this.light, required super.child});
  final SceneLight? light;

  @override
  bool updateShouldNotify(_SceneInherited o) => light == null || o.light == null ? light != o.light : !light!.same(o.light!);
}

class _SceneScopeState extends State<SceneScope> {
  final _shades = _Shades();
  VeilMap? _map;
  double _w = 1, _h = 1;
  bool _ready = false;

  bool _broken = false;
  ImageStream? _stream;
  ImageStreamListener? _on;

  void _listen() {
    _drop();
    final img = widget.image;
    if (img == null) return;
    final on = _on = ImageStreamListener((i, _) async {
      final w = i.image.width * 1.0, h = i.image.height * 1.0;
      VeilMap? map;
      try {
        map = await VeilMap.of(i.image);
      } catch (_) {}
      i.dispose();
      if (!mounted || widget.image != img) return;
      setState(() {
        _map = map;
        _w = w;
        _h = h;
        _ready = true;
      });
    }, onError: (_, _) {
      if (mounted && widget.image == img) setState(() => _broken = true);
    });
    _stream = img.resolve(createLocalImageConfiguration(context))..addListener(on);
  }

  void _drop() {
    if (_on case final on?) _stream?.removeListener(on);
    _stream = null;
    _on = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream == null) _listen();
  }

  @override
  void didUpdateWidget(SceneScope old) {
    super.didUpdateWidget(old);
    if (old.image == widget.image) return;
    _map = null;
    _ready = _broken = false;
    _listen();
  }

  @override
  void dispose() {
    _drop();
    _shades.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SceneInherited(
        light: widget.image == null || _broken ? null : SceneLight._(context, _shades, widget.image!, _map, _w, _h, widget.focus, widget.dim, _ready),
        child: widget.child,
      );
}

const sceneGlow = [Shadow(color: Color(0x8C000000), blurRadius: 14), Shadow(color: Color(0x73000000), blurRadius: 3)];

class SceneShade extends StatelessWidget {
  const SceneShade({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l = SceneScope.of(context);
    return _Spot(light: l, child: DefaultTextStyle.merge(style: TextStyle(shadows: l == null ? null : sceneGlow), child: child));
  }
}

class _Spot extends SingleChildRenderObjectWidget {
  const _Spot({required this.light, required Widget super.child});
  final SceneLight? light;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderShade(light);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) => (renderObject as _RenderShade).light = light;
}

class _RenderShade extends RenderProxyBox {
  _RenderShade(this._light);

  SceneLight? _light;
  set light(SceneLight? v) {
    if (v == _light) return;
    _light?._shades.remove(this);
    _light = v;
    markNeedsPaint();
  }

  @override
  void detach() {
    _light?._shades.remove(this);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final l = _light, box = l?.box;
    if (l != null && box != null && box.attached) {
      l._shades.put(this, MatrixUtils.transformRect(getTransformTo(box), Offset.zero & size));
    }
    super.paint(context, offset);
  }
}

class _Shades extends ChangeNotifier {
  final at = <_RenderShade, Rect>{};
  bool _told = false, _gone = false;

  void put(_RenderShade s, Rect r) {
    if (at[s] == r) return;
    at[s] = r;
    _tell();
  }

  void remove(_RenderShade s) {
    if (at.remove(s) != null) _tell();
  }

  void _tell() {
    if (_told) return;
    _told = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _told = false;
        if (!_gone) notifyListeners();
      })
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

class SceneShadeLayer extends StatelessWidget {
  const SceneShadeLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final l = SceneScope.of(context);
    if (l == null) return const SizedBox.expand();
    final up = (MediaQuery.maybeSizeOf(context)?.width ?? 600) < 600 ? TopRoom.of(context) : 0.0;
    return LayoutBuilder(
      builder: (_, c) => ListenableBuilder(
        listenable: l._shades,
        builder: (_, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: l.veil(c.biggest, up)),
          duration: Mo.slow,
          builder: (_, a, _) => a < .01 ? const SizedBox.expand() : ColoredBox(color: Color.fromRGBO(0, 0, 0, a), child: const SizedBox.expand()),
        ),
      ),
    );
  }
}
