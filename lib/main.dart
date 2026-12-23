import 'logic/sync.dart';
import 'mobile/m_widgets.dart';
import 'dart:async';
import 'mobile/m_kit.dart' show debugPhone;
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'dart:ui' show ImageByteFormat;
import 'package:flutter/material.dart';
import 'ui/settings/settings_view.dart';
import 'ui/habits/habits_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'app/ui_scale.dart';
import 'app/desk/host.dart';
import 'app/desk/app.dart';
import 'app/desk/shape.dart';
import 'app/nav.dart';
import 'app/shell.dart';
import 'app/theme.dart';
import 'app/wallpaper.dart';
import 'data/app_state.dart';
import 'data/demo.dart';
import 'data/vault.dart';
import 'logic/debug_log.dart';
import 'logic/assistant.dart';
import 'logic/calendars.dart';
import 'ui/notes/graph_view.dart';
import 'ui/study/study_view.dart' show StudyNav;
import 'ui/files/files_view.dart' show FilesNav;
import 'ui/notes/notes_view.dart';
import 'ui/alerts.dart';
import 'ui/canvas/canvas_view.dart' show CanvasNav;
import 'ui/board/board_view.dart' show BoardNav;
import 'ui/canvas/draw_board.dart';
import 'ui/lock.dart';
import 'logic/backups.dart';
import 'logic/live_cards.dart';
import 'logic/system_notifications.dart';
import 'app/native/drag_zone.dart' show NativeWindow;
import 'app/native/glass.dart';
import 'app/native/win_native.dart' show isLinuxDesktop;
import 'ui/kit.dart' show TapOrigin;
import 'ui/calendar/calendar_view.dart' show CalendarView, CalMode;
import 'ui/home/home_view.dart' show HomeView;
import 'ui/stats/stats_view.dart' show StatsView;
import 'ui/focus/focus_view.dart';
import 'ui/mascot.dart';
import 'app/lang.dart';
import 'app/look.dart';
import 'app/look_curtain.dart';

Future<void> main([List<String> args = const []]) async {
  TiqoBinding.ensureInitialized();
  if (!kIsWeb && Platform.isAndroid) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarDividerColor: Colors.transparent,
    ));
  }
  final dataArg = kDebugMode ? args.where((a) => a.startsWith('--data=')).firstOrNull : null;
  await Lang.apply('');
  final state = await AppState.load(path: dataArg?.substring(7), alongside: Vault.instance.open);
  await Lang.apply(state.setting<String>('lang', ''));
  UiScale.apply(UiScale.read(state));
  if (dataArg != null) logErrorsTo('${dataArg.substring(7)}/errors.log');
  const demoBuild = bool.fromEnvironment('TIQO_DEMO');
  if ((kDebugMode && args.contains('--demo')) || demoBuild) {
    seedDemo(state);
    seedDemoProject(state);
    seedDemoMore(state);
    seedDemoStress(state);
  }
  await Vault.instance.load();
  if ((kDebugMode && args.contains('--demo')) || demoBuild) seedDemoAll(Vault.instance, dataArg?.substring(7) ?? Directory.systemTemp.path);
  TapOrigin.init();
  final debugNav = kDebugMode && args.any((a) => a.startsWith('--') && !a.startsWith('--data=') && a != '--background');
  if (!debugNav && state.setting('restoreNav', true)) {
    final raw = state.setting<String>('lastNav', '');
    if (raw.isNotEmpty) {
      try {
        Nav.instance.restore((jsonDecode(raw) as Map).cast<String, Object?>());
      } catch (_) {}
    }
  }
  Timer? navSave;
  Nav.instance.addListener(() {
    navSave?.cancel();
    navSave = Timer(const Duration(milliseconds: 800), () => state.setSettingQuiet('lastNav', jsonEncode(Nav.instance.snapshot())));
  });
  WidgetsBinding.instance.addPostFrameCallback((_) {
    NativeWindow.sendLabels();
    NativeWindow.onCapture = () {
      Nav.instance.go(Dest.today);
      Nav.instance.requestQuickAdd();
    };
    NativeWindow.keepInTray(state.setting('keepTray', true));
    void still() => NativeWindow.still(state.reduceMotion);
    state.addListener(still);
    still();
  });
  if (dataArg == null) Future.delayed(const Duration(seconds: 20), AutoBackup.runIfDue);
  if (dataArg == null) Timer.periodic(const Duration(hours: 1), (_) => AutoBackup.runIfDue());
  unawaited(_afterFirstFrame(sync: dataArg == null));
  for (final a in args) {
    if (a.startsWith('--calmode=') && kDebugMode) CalendarView.debugMode = CalMode.values.byName(a.substring(10));
    if (a.startsWith('--scroll=') && kDebugMode) HomeView.debugScroll = StatsView.debugScroll = double.tryParse(a.substring(9)) ?? 0;
    if (a.startsWith('--dest=')) {
      final d = Dest.values.where((x) => x.name == a.substring(7)).firstOrNull;
      if (d != null) Nav.instance.go(d);
    }
    if (a.startsWith('--sketch-scene=') && kDebugMode) {
      final f = File(a.substring(15));
      if (f.existsSync()) DrawBoard.debugScene = f.readAsStringSync();
    }
    if (a.startsWith('--sketch-tool=') && kDebugMode) DrawBoard.debugTool = a.substring(14);
    if (a == '--sketch') {
      final k = Vault.instance.sketches.values.firstOrNull ?? Vault.instance.newSketch();
      CanvasNav.open = k.id;
      Nav.instance.go(Dest.canvas);
    }
    if (a == '--palette' && kDebugMode) Shell.debugPalette = true;
    if (a == '--more' && kDebugMode) Shell.debugMore = true;
    if (a == '--phone' && kDebugMode) debugPhone = true;
    if (a.startsWith('--dialog=') && kDebugMode) Shell.debugDialog = a.substring(9);
    if (a == '--graph-panel' && kDebugMode) NoteGraph.debugPanel = true;
    if (a == '--boards' && kDebugMode) {
      seedDemoNotes(Vault.instance);
      if (Vault.instance.boards.isEmpty) seedDemoBoard(Vault.instance);
      Nav.instance.go(Dest.board);
    }
    if (a == '--board' && kDebugMode) {
      seedDemoNotes(Vault.instance);
      final b = Vault.instance.boards.values.firstOrNull ?? seedDemoBoard(Vault.instance);
      BoardNav.open = b.id;
      Nav.instance.go(Dest.board);
    }
    if (a.startsWith('--backdrop=') && kDebugMode) state.setSetting('backdrop', a.substring(11));
    if (a.startsWith('--layout=') && kDebugMode) state.setSetting('layout', a.substring(9));
    if (a == '--top' && kDebugMode) state.setSetting('topPinned', true);
    if (a == '--flat' && kDebugMode) state.setSetting('frame', 'flat');
    if (a.startsWith('--set=') && kDebugMode) {
      final kv = a.substring(6).split('=');
      if (kv.length == 2) {
        final v = kv[1];
        state.setSetting(kv[0], v == 'true' ? true : (v == 'false' ? false : (int.tryParse(v) ?? double.tryParse(v) ?? v)));
      }
    }
    if (a == '--task' && kDebugMode) {
      final t = state.tasks.values.where((t) => t.isOpen).firstOrNull;
      if (t != null) Nav.instance.openTask = t.id;
    }
    if (a == '--new-habit' && kDebugMode) HabitNav.debugNew = true;
    if (a.startsWith('--habit=') && kDebugMode) {
      HabitNav.open.value = state.habits.values.where((x) => x.name == a.substring(8)).firstOrNull?.id;
      Nav.instance.go(Dest.habits);
    }
    if (a == '--new-subject' && kDebugMode) {
      StudyNav.debugNew = true;
      Nav.instance.go(Dest.study);
    }
    if (a.startsWith('--settings=') && kDebugMode) {
      SettingsView.debugSec = a.substring(11);
      Nav.instance.go(Dest.settings);
    }
    if (a.startsWith('--right=') && kDebugMode) {
      final r = a.substring(8);
      Nav.instance.right = r == 'none' ? null : r;
      Nav.instance.sidePanel = r != 'none';
    }
    if (a.startsWith('--study') && kDebugMode) {
      seedDemoStudy(Vault.instance);
      if (a.startsWith('--study=')) StudyNav.open = Vault.instance.subjects.values.where((x) => x.name == a.substring(8)).firstOrNull?.id;
      Nav.instance.go(Dest.study);
    }
    if (a.startsWith('--subject-tab=') && kDebugMode) StudyNav.tab = a.substring(14);
    if (a.startsWith('--file=') && kDebugMode) {
      FilesNav.open = a.substring(7);
      Nav.instance.go(Dest.files);
    }
    if (a.startsWith('--note=') && kDebugMode) {
      seedDemoNotes(Vault.instance);
      NoteNav.instance.openNote(Vault.instance.byTitle(a.substring(7))?.id);
      Nav.instance.go(Dest.notes);
    }
    if (a == '--sketch' && kDebugMode) {
      CanvasNav.open = Vault.instance.sketches.values.firstOrNull?.id;
      Nav.instance.go(Dest.canvas);
    }
    if (a == '--graph' && kDebugMode) {
      seedDemoNotes(Vault.instance);
      NoteNav.instance.mode = 'graph';
      Nav.instance.go(Dest.notes);
    }
    if (a == '--kanban=todo' && kDebugMode) {
      state.setView(const Sel.smart(SmartList.all), 'kanban');
      Nav.instance.select(const Sel.smart(SmartList.all));
    }
    if (a == '--kanban' && kDebugMode) {
      final l = state.lists.values.where((x) => x.sections.isNotEmpty).firstOrNull;
      if (l != null) {
        state.updateList(l, (x) => x.view = 'kanban');
        Nav.instance.select(Sel.list(l.id));
      }
    }
    if (a == '--timeline' && kDebugMode) {
      seedDemoProject(state);
      final l = state.lists.values.where((x) => x.name == 'Lanzamiento de la app').firstOrNull;
      if (l != null) Nav.instance.select(Sel.list(l.id));
    }
    if (a.startsWith('--smart=') && kDebugMode) {
      final k = SmartList.values.where((x) => x.name == a.substring(8)).firstOrNull;
      if (k != null) Nav.instance.select(Sel.smart(k));
    }
    if (a.startsWith('--list=')) {
      final l = state.lists.values.where((x) => x.name.toLowerCase() == a.substring(7).toLowerCase()).firstOrNull;
      if (l != null) Nav.instance.select(Sel.list(l.id));
    }
  }
  await LiveCards.restoreFocus();
  await WindowGlass.init();
  await Wallpaper.instance.init();
  await Wallpaper.instance.prepareWindow();
  if (state.setting('mcpOn', false)) startMcp();
  syncStale();
  final preview = kDebugMode ? args.where((a) => a.startsWith('--island-preview=')).firstOrNull?.substring(17) : null;
  DeskIsland.debugMode = preview;
  if (preview == 'focus') FocusController.instance.start();
  final setup = await HomeWidgets.configureId();
  if (setup != null) {
    runApp(ChangeNotifierProvider.value(value: state, child: WidgetSetupApp(id: setup)));
    return;
  }
  (DeskIslandHost.supported && preview == null ? runWidget : runApp)(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: state),
      ChangeNotifierProvider.value(value: Nav.instance),
      ChangeNotifierProvider.value(value: FocusController.instance),
      ChangeNotifierProvider.value(value: Wallpaper.instance),
      ChangeNotifierProvider.value(value: Vault.instance),
      ChangeNotifierProvider.value(value: NoteNav.instance),
    ],
    child: preview != null
        ? const _IslandPreview()
        : (DeskIslandHost.supported ? const DeskIslandViews(app: TiqoApp()) : const TiqoApp()),
  ));
  final pull = kDebugMode ? double.tryParse(args.where((a) => a.startsWith('--pull=')).firstOrNull?.substring(7) ?? '') : null;
  if (pull != null) {
    Future.delayed(const Duration(seconds: 3), () {
      ScrollableState? best;
      void visit(Element e) {
        if (e is StatefulElement && e.state is ScrollableState) {
          final st = e.state as ScrollableState;
          if (st.position.axis == Axis.vertical && st.position.hasContentDimensions && st.position.maxScrollExtent > 0) {
            if (best == null || st.position.viewportDimension > best!.position.viewportDimension) best = st;
          }
        }
        e.visitChildren(visit);
      }

      WidgetsBinding.instance.rootElement?.visitChildren(visit);
      final b = best;
      if (b != null) b.position.jumpTo(pull < 0 ? b.position.maxScrollExtent : pull.clamp(0, b.position.maxScrollExtent));
    });
  }
  final shot = kDebugMode ? args.where((a) => a.startsWith('--shot=')).firstOrNull?.substring(7) : null;
  if (shot != null) {
    Future.delayed(const Duration(seconds: 7), () async {
      try {
        final rv = WidgetsBinding.instance.renderViews.first;
        final dpr = rv.flutterView.devicePixelRatio;
        final layer = rv.debugLayer! as OffsetLayer;
        final img = await layer.toImage(Offset.zero & (rv.size * dpr), pixelRatio: 1);
        final png = await img.toByteData(format: ImageByteFormat.png);
        await File(shot).writeAsBytes(png!.buffer.asUint8List());
      } catch (e) {
        debugPrint('shot: $e');
      }
      exit(0);
    });
  }
}

Future<void> _afterFirstFrame({required bool sync}) async {
  await Future.any([WidgetsBinding.instance.waitUntilFirstFrameRasterized, Future<void>.delayed(const Duration(seconds: 4))]);
  unawaited(SystemNotifications.init());
  await Future<void>.delayed(const Duration(milliseconds: 400));
  unawaited(HomeWidgets.init());
  LiveCards.init();
  if (!sync) return;
  await Future<void>.delayed(const Duration(seconds: 2));
  Sync.start();
}

class TiqoApp extends StatelessWidget {
  const TiqoApp({super.key});

  @override
  Widget build(BuildContext context) {
    context.select<AppState, (Color, AppStyle, String, String, String, double, double, double)>(
        (s) => (s.accent, s.style, s.setting<String>('look', 'dark'), s.setting<String>('layout', 'studio'), s.setting<String>('font', 'Inter'), s.setting<double>('textScale', 1.0), accentStrength, UiScale.read(s)));
    Look.instance.start();
    final s = context.read<AppState>();
    final wp = context.watch<Wallpaper>();
    final glass = wp.active;
    final sys = wp.system;
    final studio = s.setting('layout', 'studio') == 'studio';
    final accent = wp.active && wp.useAutoAccent && wp.autoAccent != null ? wp.autoAccent! : s.accent;
    return MaterialApp(
      title: 'Tiqotiqo',
      debugShowCheckedModeBanner: false,
      navigatorKey: Nav.instance.navigatorKey,
      themeMode: C.light ? ThemeMode.light : ThemeMode.dark,
      theme: buildTheme(Brightness.light, accent, s.style, glass: glass, sysGlass: sys),
      darkTheme: buildTheme(Brightness.dark, accent, s.style, glass: glass, sysGlass: sys),
      builder: (context, child) {
        Wallpaper.instance.applyWindow(Theme.of(context).brightness == Brightness.dark);
        NativeWindow.look(light: C.light, color: studio && !C.light ? Colors.black : C.bg);
        final media = UiScale.media(MediaQuery.of(context));
        return MediaQuery(data: media, child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: C.light ? Brightness.dark : Brightness.light,
          statusBarBrightness: C.light ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarDividerColor: Colors.transparent,
          systemNavigationBarIconBrightness: C.light ? Brightness.dark : Brightness.light,
          systemNavigationBarContrastEnforced: false,
          systemStatusBarContrastEnforced: false,
        ),
        child: LookCurtain(child: Stack(children: [
        if (isLinuxDesktop && !WindowGlass.on) Positioned.fill(child: ColoredBox(color: C.light ? C.bg : const Color(0xFF000000))),
        Positioned.fill(
            child: wp.active
                ? (wp.hasImage
                    ? (studio || wp.texture == 4 || !wp.rootTexture
                        ? const Backdrop()
                        : const Stack(fit: StackFit.expand, children: [Backdrop(contentFrame: true), Opacity(opacity: .35, child: Backdrop(textured: true))]))
                    : const SizedBox.expand())
                : ColoredBox(color: studio && !C.light ? Colors.black : Tq.of(context).chrome)),
        if (wp.hasImage && !studio)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.black.withValues(alpha: .28), Colors.black.withValues(alpha: .08), Colors.black.withValues(alpha: .35)],
                  ),
                ),
              ),
            ),
          ),
        if (child != null)
          CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Nav.instance.navigatorKey.currentState?.maybePop()},
            child: ShadTheme(
              data: ShadThemeData(
                brightness: C.light ? Brightness.light : Brightness.dark,
                colorScheme: C.light ? ShadZincColorScheme.light(background: C.s5, card: C.s5, popover: C.s5, border: C.line, input: C.line, mutedForeground: C.muted) : const ShadZincColorScheme.dark(
                  background: Color(0xFF171717),
                  card: Color(0xFF1B1B1B),
                  popover: Color(0xFF1B1B1B),
                  border: Color(0xFF2A2A2A),
                  input: Color(0xFF2A2A2A),
                  mutedForeground: Color(0xFFA3A3A3),
                ),
                textTheme: ShadTextTheme(family: appFont),
              ),
              child: MediaQuery(data: media.copyWith(textScaler: TextScaler.linear(textScale)), child: child),
            ),
          ),
        const Positioned.fill(child: MascotPet()),
      ]))));
      },
      themeAnimationCurve: Mo.enter,
      themeAnimationDuration: Look.turning ? Duration.zero : const Duration(milliseconds: 350),
      locale: Locale(Lang.code),
      supportedLocales: const [Locale('es'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const LockGate(child: AlertLayer(child: Shell())),
    );
  }
}

class _IslandPreview extends StatelessWidget {
  const _IslandPreview();

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2B3A55), Color(0xFF6B4E71), Color(0xFF1E2A38)])),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: IslandShape.window.width,
              height: IslandShape.window.height,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(size: IslandShape.window),
                child: const DeskIslandApp(),
              ),
            ),
          ),
        ]),
      );
}
