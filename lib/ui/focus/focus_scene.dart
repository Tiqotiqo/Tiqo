import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/tokens.dart';
import '../../app/lang.dart';
import '../../app/veil_map.dart';
import '../../data/app_state.dart';
import 'focus_view.dart' show FocusController;

class FocusPainting {
  const FocusPainting(this.id, this.name, this.title, this.author, this.year, this.museum, this.focus);
  final String id, name, title, author, year, museum;
  final Offset focus;
  String get asset => 'assets/focus/$id.webp';
  String get move => 'assets/focus/${id}_move.webp';
}

const _nga = 'National Gallery of Art, Washington';

List<FocusPainting> get focusPaintings => [
      FocusPainting('moonlight', tr('Moonlight', 'Claro de luna'), 'Moonlight', 'Claude-Joseph Vernet', '1772', _nga, const Offset(.5, .62)),
      FocusPainting('wheat', tr('Wheat field', 'Trigal'), 'Wheat Field with Cypresses', 'Vincent van Gogh', '1889', 'The Metropolitan Museum of Art, New York', const Offset(.72, .45)),
      FocusPainting('river', tr('River of light', 'Río de luz'), 'El Rio de Luz (The River of Light)', 'Frederic Edwin Church', '1877', _nga, const Offset(.68, .5)),
      FocusPainting('footbridge', tr('Water lilies', 'Nenúfares'), 'The Japanese Footbridge', 'Claude Monet', '1899', _nga, const Offset(.5, .4)),
      FocusPainting('seine', tr('The Seine', 'El Sena'), 'The Seine at Giverny', 'Claude Monet', '1897', _nga, const Offset(.7, .5)),
      FocusPainting('keelmen', tr('Harbor', 'Puerto'), 'Keelmen Heaving in Coals by Moonlight', 'J. M. W. Turner', '1835', _nga, const Offset(.42, .5)),
      FocusPainting('bridge', tr('Fog', 'Niebla'), 'Waterloo Bridge, London, at Sunset', 'Claude Monet', '1904', _nga, const Offset(.4, .55)),
      FocusPainting('sea', tr('Open sea', 'Mar bravo'), 'The Much Resounding Sea', 'Thomas Moran', '1884', _nga, const Offset(.36, .5)),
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
      if (seen != _seen) setState(() => _seen = seen);
    });
    _bye = Timer(const Duration(seconds: 9), () {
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
    final art = _art, move = _move, shader = _shader;
    final ready = art != null && move != null && shader != null;
    _clock.want(this, ready && !still && _seen && TickerMode.valuesOf(context).enabled && (running || (_hello && !started)));
    if (art == null) return const SizedBox.expand();
    return RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _LivingPainter(art.image, move?.image, shader, _clock, widget.painting.focus)),
    );
  }
}

ImageProvider sceneImage(FocusPainting p) => ResizeImage(AssetImage(p.asset), width: 1920, policy: ResizeImagePolicy.fit);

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

class SceneVeil extends StatefulWidget {
  const SceneVeil({super.key, required this.image, required this.dim, this.focus = const Offset(.5, .5), this.half = 330, this.aside = 0});
  final ImageProvider image;
  final double dim;

  final double half, aside;
  final Offset focus;

  @override
  State<SceneVeil> createState() => _SceneVeilState();
}

class _SceneVeilState extends State<SceneVeil> {
  VeilMap? _map;
  double _w = 1, _h = 1;
  ImageStream? _stream;
  late final _on = ImageStreamListener((i, _) async {
    final w = i.image.width * 1.0, h = i.image.height * 1.0;
    final map = await VeilMap.of(i.image);
    i.dispose();
    if (mounted) {
      setState(() {
        _map = map;
        _w = w;
        _h = h;
      });
    }
  }, onError: (_, _) {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream ??= widget.image.resolve(createLocalImageConfiguration(context))..addListener(_on);
  }

  @override
  void dispose() {
    _stream?.removeListener(_on);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _SceneVeilPainter(_map, _w, _h, widget.dim, widget.focus, widget.half, widget.aside)));
}

class _SceneVeilPainter extends CustomPainter {
  _SceneVeilPainter(this.map, this.w, this.h, this.dim, this.focus, this.half, this.aside);
  final VeilMap? map;
  final double w, h, dim, half, aside;

  static const _fade = 260.0;
  final Offset focus;

  @override
  void paint(Canvas canvas, Size size) {
    final m = map, k = ((dim - .1) / .8).clamp(0.0, 1.0), limit = .32 - .26 * k * k;
    if (m == null) return canvas.drawRect(Offset.zero & size, Paint()..color = Color.fromRGBO(0, 0, 0, 1 - limit));
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final box = sceneBox(size, w, h, focus), least = dim * .4, mid = size.width / 2 + aside;
    final full = m.need(veil: Colors.black, limit: limit, light: false, least: least);
    final hold = half + box.width / VeilMap.cols;
    final need = [
      for (final (i, v) in full.indexed) v - (v - least) * Mo.move.transform((((box.left + box.width * (i % (VeilMap.cols + 1)) / VeilMap.cols - mid).abs() - hold) / _fade).clamp(0.0, 1.0)),
    ];
    m.paint(canvas, box, need, Colors.black);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SceneVeilPainter o) => o.map != map || o.dim != dim || o.focus != focus || o.half != half || o.aside != aside;
}
