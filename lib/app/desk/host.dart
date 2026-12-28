import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import '../lang.dart';
import '../nav.dart';
import '../../data/app_state.dart';
import '../../ui/common.dart' show toast;

class IslandDrop {
  const IslandDrop({this.files = const [], this.text = '', this.at});
  final List<String> files;
  final String text;
  final Offset? at;
}

class DeskIslandHost {
  const DeskIslandHost._();

  static const _channel = MethodChannel('tiqo/island');
  static final view = ValueNotifier<FlutterView?>(null);
  static final hidden = ValueNotifier<bool>(false);
  static final blurred = ValueNotifier<int>(0);
  static int? _viewId;
  static bool _wanted = false;
  static bool _listening = false;
  static Future<void> _queue = Future.value();

  static final drag = ValueNotifier<Offset?>(null);
  static final drop = ValueNotifier<IslandDrop?>(null);

  static final capture = ValueNotifier<int>(0);

  static final notch = ValueNotifier<double>(0);

  static bool get supported => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  static bool get showing => view.value != null && !hidden.value;

  static bool get followsShape => !kIsWeb && Platform.isWindows;

  static void want(bool on) {
    if (!supported || on == _wanted) return;
    _wanted = on;
    _queue = _queue.then((_) => on ? _open() : _close());
  }

  static void _listen() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      final a = call.arguments;
      switch (call.method) {
        case 'hidden':
          hidden.value = a == true;
        case 'typing':
          if (a != true) blurred.value++;
        case 'drag':
          drag.value = a is List && a.length > 1 ? Offset((a[0] as num).toDouble(), (a[1] as num).toDouble()) : null;
        case 'drop':
          if (a is Map) drop.value = IslandDrop(files: [for (final f in a['files'] as List? ?? const []) '$f'], text: '${a['text'] ?? ''}', at: a['x'] is num && a['y'] is num ? Offset((a['x'] as num).toDouble(), (a['y'] as num).toDouble()) : drag.value);
          drag.value = null;
        case 'capture':
          capture.value++;
        case 'notch':
          notch.value = (a as num?)?.toDouble() ?? 0;
      }
      return null;
    });
  }

  static Future<void> _open() async {
    if (!_wanted) return;
    _listen();
    try {
      _viewId = await _channel.invokeMethod<int>(
        'open',
        PlatformDispatcher.instance.engineId,
      );
      refresh();
    } catch (e) {
      debugPrint('Desk island could not open: $e');
      _wanted = false;
      _explain();
    }
  }

  static final _born = DateTime.now();

  static void _explain() {
    if (DateTime.now().difference(_born) < const Duration(seconds: 6)) return;
    final context = Nav.instance.navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    toast(context, tr('This desktop doesn\'t allow bars pinned on top of the rest.', 'Este escritorio no deja poner barras fijas encima del resto.'), bad: true);
  }

  static Future<void> _close() async {
    if (_wanted) return;
    _viewId = null;
    view.value = null;
    hidden.value = false;
    drag.value = null;
    await WidgetsBinding.instance.endOfFrame;
    try {
      await _channel.invokeMethod('close');
    } catch (e) {
      debugPrint('Desk island could not close: $e');
    }
  }

  static void refresh() {
    final id = _viewId;
    if (id == null) return;
    for (final candidate in PlatformDispatcher.instance.views) {
      if (candidate.viewId == id) {
        view.value = candidate;
        return;
      }
    }
  }

  static Future<void> shape(Int32List points) async {
    if (view.value == null) return;
    try {
      await _channel.invokeMethod('shape', points);
    } catch (e) {
      debugPrint('Desk island shape failed: $e');
    }
  }

  static Future<void> keyboard(bool take) async {
    if (view.value == null) return;
    try {
      await _channel.invokeMethod('keyboard', take);
    } catch (e) {
      debugPrint('Desk island keyboard failed: $e');
    }
  }

  static Future<void> showApp() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod('app');
    } catch (e) {
      debugPrint('Desk island could not raise Tiqo: $e');
    }
  }
}

class DeskIslandViews extends StatefulWidget {
  const DeskIslandViews({super.key, required this.app});

  final Widget app;

  @override
  State<DeskIslandViews> createState() => _DeskIslandViewsState();
}

class _DeskIslandViewsState extends State<DeskIslandViews>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeskIslandHost.view.addListener(_changed);
  }

  @override
  void dispose() {
    DeskIslandHost.view.removeListener(_changed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  void didChangeMetrics() => DeskIslandHost.refresh();

  @override
  Widget build(BuildContext context) {
    final on = context.select<AppState, bool>((s) => s.setting('deskIsland', false));
    DeskIslandHost.want(on);
    final island = DeskIslandHost.view.value;
    return ViewCollection(
      views: [
        WidgetsBinding.instance.wrapWithDefaultView(widget.app),
        if (island != null) View(view: island, child: const DeskIslandApp()),
      ],
    );
  }
}
