import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/nlp.dart';
import '../../logic/reminders.dart';
import '../../mobile/m_kit.dart' show MTick;
import '../../ui/alerts.dart' show openAlert;
import '../../ui/common.dart' show fmtTime;
import '../../ui/focus/focus_view.dart';
import '../../ui/study/study_view.dart' show StudyNav, addStudyFiles;
import '../icons.dart';
import '../lang.dart';
import '../nav.dart';
import '../theme.dart';
import 'host.dart';
import 'live.dart';
import 'panel.dart';
import 'parts.dart';
import 'shape.dart';

class DeskIslandApp extends StatelessWidget {
  const DeskIslandApp({super.key});

  static (Color, AppStyle, String)? _for;
  static ThemeData? _theme;

  static ThemeData themeFor(Color accent, AppStyle style, String font) {
    if (_for == (accent, style, font)) return _theme!;
    final light = C.light;
    C.light = false;
    try {
      final base = buildTheme(Brightness.dark, accent, style);
      _theme = base.copyWith(
        scaffoldBackgroundColor: Colors.transparent,
        canvasColor: Colors.transparent,
        tooltipTheme: TooltipThemeData(
          waitDuration: const Duration(milliseconds: 500),
          decoration: BoxDecoration(color: Dk.s6, borderRadius: BorderRadius.circular(R.sm)),
          textStyle: islText(Fs.xs, w: FontWeight.w500),
          padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 5),
        ),
      );
      _for = (accent, style, font);
      return _theme!;
    } finally {
      C.light = light;
    }
  }

  @override
  Widget build(BuildContext context) {
    final (accent, style, font, _) = context.select<AppState, (Color, AppStyle, String, String)>((s) => (s.accent, s.style, s.setting<String>('font', 'Inter'), Lang.code));
    return MaterialApp(
      title: 'Tiqotiqo',
      color: Colors.transparent,
      debugShowCheckedModeBanner: false,
      theme: themeFor(accent, style, font),
      themeMode: ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      locale: Locale(Lang.code),
      supportedLocales: const [Locale('es'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: 1.1, child: child!),
      home: const DeskIsland(),
    );
  }
}

enum _Mode { pill, card, open, drop }

class _Notice {
  const _Notice({required this.id, required this.icon, required this.title, this.sub = '', this.tint, this.acts = const [], this.life = const Duration(seconds: 9), this.alert, this.onOpen});
  final String id;
  final IconData icon;
  final String title;
  final String sub;
  final Color? tint;
  final List<(String, IconData?, VoidCallback)> acts;
  final Duration life;
  final Alert? alert;
  final VoidCallback? onOpen;
}

class DeskIsland extends StatefulWidget {
  const DeskIsland({super.key});

  static String? debugMode;

  @override
  State<DeskIsland> createState() => _DeskIslandState();
}

class _DeskIslandState extends State<DeskIsland> with TickerProviderStateMixin {
  static final _grow = SpringDescription.withDampingRatio(mass: 1, stiffness: 260, ratio: .82);
  static final _shrink = SpringDescription.withDampingRatio(mass: 1, stiffness: 300, ratio: .94);
  static const _maxFile = 25 * 1024 * 1024;

  late IslandMotion _motion;
  _Mode _mode = _Mode.pill;
  IslTab _tab = IslTab.today;
  final _notices = <_Notice>[];
  Timer? _hoverTimer;
  Timer? _cardTimer;
  Timer? _clock;
  bool _typing = false;
  bool _hovering = false;
  bool _started = false;
  double _ratio = 1;
  Int32List? _sent;
  final Set<String> _warned = {};
  final Set<String> _carded = {};
  int _doneSeen = 0;
  Live? _main;
  Live? _side;
  final _add = FocusNode(debugLabel: 'isla: apuntar');

  FocusController get _f => FocusController.instance;
  _Notice? get _notice => _notices.firstOrNull;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ratio = MediaQuery.devicePixelRatioOf(context);
    if (!_started) {
      _started = true;
      _debug();
      _doneSeen = _f.doneCount;
      _pickLive();
      _motion = IslandMotion(this, _target());
      _motion.tick.addListener(_follow);
      _f.addListener(_focusChanged);
      Reminders.instance.addListener(_alertsChanged);
      DeskIslandHost.hidden.addListener(_hiddenChanged);
      DeskIslandHost.blurred.addListener(_stopTyping);
      DeskIslandHost.drag.addListener(_dragged);
      DeskIslandHost.drop.addListener(_dropped);
      DeskIslandHost.capture.addListener(_captured);
      DeskIslandHost.notch.addListener(_refresh);
      _nextMinute();
      WidgetsBinding.instance.addPostFrameCallback((_) => _alertsChanged());
    }
    _sent = null;
    _sendShape(_motion.shape(MediaQuery.sizeOf(context).width));
  }

  void _debug() {
    final m = DeskIsland.debugMode;
    if (m == null) return;
    final tab = IslTab.values.asNameMap()[m == 'open' ? 'today' : m];
    if (tab != null) {
      _mode = _Mode.open;
      _tab = tab;
    }
    if (m == 'card') {
      _notices.add(_Notice(id: 'debug', icon: IcF.bell, title: tr('Finish the navigation', 'Terminar la navegación'), sub: tr('In 5 min · Web redesign', 'En 5 min · Rediseño web'), acts: [
        (tr('Done', 'Hecho'), Ic.check, _dropNotice),
        (tr('10 min', '10 min'), Ic.clock, _dropNotice),
        (tr('Open', 'Abrir'), null, _dropNotice),
      ]));
      _mode = _Mode.card;
    }
  }

  @override
  void dispose() {
    DeskIslandHost.hidden.removeListener(_hiddenChanged);
    DeskIslandHost.blurred.removeListener(_stopTyping);
    DeskIslandHost.drag.removeListener(_dragged);
    DeskIslandHost.drop.removeListener(_dropped);
    DeskIslandHost.capture.removeListener(_captured);
    DeskIslandHost.notch.removeListener(_refresh);
    Reminders.instance.removeListener(_alertsChanged);
    _f.removeListener(_focusChanged);
    _hoverTimer?.cancel();
    _cardTimer?.cancel();
    _clock?.cancel();
    _motion.dispose();
    _add.dispose();
    super.dispose();
  }

  void _refresh() => mounted ? setState(() {}) : null;

  void _nextMinute() {
    final now = DateTime.now();
    _clock = Timer(Duration(milliseconds: 60050 - now.second * 1000 - now.millisecond), () {
      if (!mounted) return;
      _nextMinute();
      _checkSoon();
      setState(() {});
    });
  }

  void _pickLive() {
    final live = liveNow(AppState.instance, _f, DateTime.now());
    _main = live.firstOrNull;
    _side = live.length > 1 ? live[1] : null;
  }


  void _focusChanged() {
    if (_f.doneCount == _doneSeen) return;
    _doneSeen = _f.doneCount;
    final work = _f.phase == FocusPhase.work;
    final going = _f.running;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notices.removeWhere((n) => n.id == 'focus');
      _show(_Notice(
        id: 'focus',
        icon: work ? IcF.play : IcF.coffee,
        title: work ? tr('Break\'s over', 'Se acabó el descanso') : tr('Session complete', 'Sesión completada'),
        sub: work ? tr('Ready for another one?', '¿Vamos con otra?') : tr('Take ${_f.total ~/ 60} min off', 'Descansa ${_f.total ~/ 60} min'),
        acts: going
            ? const []
            : [
                (work ? tr('Start Focus', 'Empezar Focus') : tr('Start the break', 'Empezar descanso'), Ic.play, () {
                  _f.start();
                  _dropNotice();
                }),
                (tr('Not now', 'Ahora no'), null, _dropNotice),
              ],
      ));
    });
  }

  void _alertsChanged() {
    if (!mounted) return;
    final pending = Reminders.instance.pending;
    final keys = {for (final a in pending) a.key};
    final gone = _notices.where((n) => n.alert != null && !keys.contains(n.alert!.key)).toList();
    _carded.retainAll(keys);
    for (final a in pending) {
      if (_carded.add(a.key)) _notices.add(_ofAlert(a));
    }
    if (gone.isNotEmpty) {
      final first = gone.contains(_notice);
      _notices.removeWhere(gone.contains);
      if (first) _advance();
    }
    if (_notices.isNotEmpty && _mode == _Mode.pill) _present();
    setState(() {});
  }

  _Notice _ofAlert(Alert a) {
    final r = Reminders.instance;
    final s = AppState.instance;
    final t = s.tasks[a.taskId];
    final can = a.taskId != null || a.habitId != null || a.noteId != null || a.bookId != null;
    return _Notice(
      id: a.key,
      alert: a,
      icon: alertIcon(a),
      tint: t == null ? null : s.colorOf(t),
      title: a.title,
      sub: [if (a.body.trim().isNotEmpty) a.body.trim(), fmtTime(a.at)].join(' · '),
      life: const Duration(seconds: 14),
      onOpen: () => _openAlert(a),
      acts: [
        if (can) (a.bookId != null ? tr('I read today', 'Hoy he leído') : tr('Done', 'Hecho'), Ic.check, () => r.done(a)),
        if (can) (tr('10 min', '10 min'), Ic.clock, () => r.snooze(a, const Duration(minutes: 10))),
        (tr('Open', 'Abrir'), null, () => _openAlert(a)),
        if (!can) (tr('Got it', 'Vale'), Ic.check, () => r.dismiss(a)),
      ],
    );
  }

  void _openAlert(Alert a) {
    openAlert(a);
    DeskIslandHost.showApp();
    _fold();
  }

  void _checkSoon() {
    final now = DateTime.now();
    for (final x in dayItems(AppState.instance, now)) {
      final m = (x.start.difference(now).inSeconds / 60).ceil();
      if (m < 0 || m > 5 || x.start.isBefore(now) || !_warned.add(x.id)) continue;
      if (x.task != null && (x.task!.reminders.isNotEmpty || Reminders.instance.pending.any((a) => a.taskId == x.task!.id))) continue;
      final t = x.task;
      _show(_Notice(
        id: x.id,
        icon: x.icon,
        tint: x.color,
        title: x.title,
        sub: [tr('In $m min', 'En $m min'), if (x.sub.isNotEmpty) x.sub].join(' · '),
        onOpen: () => _openItem(x),
        acts: [
          if (t != null) (tr('Done', 'Hecho'), Ic.check, () => _finish(t)),
          if (t != null) (tr('Focus', 'Focus'), Ic.play, () => _focusOn(t)),
          (tr('Open', 'Abrir'), null, () => _openItem(x)),
        ],
      ));
    }
  }

  void _finish(Task t) {
    if (t.isOpen) AppState.instance.complete(t);
    _dropNotice();
  }

  void _focusOn(Task t) {
    _f.setTask(t.id);
    _f.start();
    _dropNotice();
  }

  void _openItem(DayItem x) {
    if (x.subject != null) {
      StudyNav.open = x.subject!.id;
      _openApp(null, Dest.study);
    } else {
      _openApp(x.task, x.task == null ? Dest.calendar : null);
    }
  }

  void _show(_Notice n) {
    _notices.removeWhere((x) => x.id == n.id);
    _notices.add(n);
    if (_mode == _Mode.pill) _present();
    if (mounted) setState(() {});
  }

  void _present() {
    if (_notice == null) return;
    _mode = _Mode.card;
    _cardTimer?.cancel();
    if (!_hovering) _cardTimer = Timer(_notice!.life, _dropNotice);
  }

  void _dropNotice() {
    if (!mounted) return;
    if (_notices.isNotEmpty) _notices.removeAt(0);
    _advance();
    setState(() {});
  }

  void _advance() {
    _cardTimer?.cancel();
    if (_mode != _Mode.card) return;
    if (_notice == null) {
      _mode = _Mode.pill;
    } else {
      _present();
    }
  }


  Size _pillSize() {
    final notch = DeskIslandHost.notch.value;
    if (notch > 0) return Size(notch + (_main == null ? 132 : 196), 38);
    return Size(switch (_main?.kind) { null => 212, LiveKind.focus => 312, LiveKind.alert => 320, _ => 356 }, 36);
  }

  IslandShape _target() {
    final width = MediaQuery.sizeOf(context).width;
    IslandShape at(Size size, double radius, [double bubble = 0]) => IslandShape.centered(size, radius, width: width, bubble: bubble);
    return switch (_mode) {
      _Mode.open => at(IslPanel.size, 30),
      _Mode.card => at(Size(452, _notice?.acts.isEmpty ?? true ? 66 : 112), _notice?.acts.isEmpty ?? true ? 28 : 31),
      _Mode.drop => at(const Size(452, 124), 31),
      _Mode.pill => at(_pillSize(), 18, _side == null ? 0 : 1),
    };
  }

  void _retarget() {
    if (!mounted) return;
    final target = _target();
    if (target == _motion.target) return;
    final from = _motion.shape(MediaQuery.sizeOf(context).width);
    final grows = target.body.height > from.body.height + 1 || target.bubble > from.bubble;
    if (!DeskIslandHost.followsShape && !Isl.still) _sendShape(IslandShape.cover(from, target));
    _motion.to(target, grows ? _grow : _shrink, jump: Isl.still, onRest: () => _sendShape(target));
  }

  void _follow() {
    if (DeskIslandHost.followsShape) _sendShape(_motion.shape(MediaQuery.sizeOf(context).width));
  }

  void _sendShape(IslandShape shape) {
    if (!mounted) return;
    final points = shape.region(_ratio);
    if (_sent != null && listEquals(_sent, points)) return;
    _sent = points;
    DeskIslandHost.shape(points);
  }

  void _setMode(_Mode mode) {
    if (!mounted || mode == _mode) return;
    if (mode != _Mode.open) _stopTyping();
    setState(() {
      _mode = mode;
      if (mode == _Mode.card) _present();
    });
  }


  void _enter() {
    _hoverTimer?.cancel();
    _hovering = true;
    if (_mode == _Mode.card) _cardTimer?.cancel();
    if (_mode != _Mode.pill) return;
    _hoverTimer = Timer(const Duration(milliseconds: 260), () => _expand(_main));
  }

  void _exit() {
    _hoverTimer?.cancel();
    _hovering = false;
    if (_mode == _Mode.card && _notice != null) {
      _cardTimer?.cancel();
      _cardTimer = Timer(const Duration(seconds: 4), _dropNotice);
    }
    if (_typing || _mode != _Mode.open) return;
    _hoverTimer = Timer(const Duration(milliseconds: 380), _fold);
  }

  void _expand(Live? about) {
    if (!mounted) return;
    _hoverTimer?.cancel();
    _tab = switch (about?.kind) {
      LiveKind.focus => IslTab.focus,
      LiveKind.now || LiveKind.next => IslTab.agenda,
      LiveKind.alert => IslTab.today,
      null => _tab,
    };
    _setMode(_Mode.open);
  }

  void _fold() => _setMode(_notice == null ? _Mode.pill : _Mode.card);

  void _typingChanged(bool typing) {
    if (typing == _typing) return;
    _typing = typing;
    DeskIslandHost.keyboard(typing);
    if (typing || _hovering || _mode != _Mode.open) return;
    _hoverTimer?.cancel();
    _hoverTimer = Timer(const Duration(milliseconds: 380), _fold);
  }

  void _stopTyping() {
    if (!_typing) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _typingChanged(false);
  }

  void _escape() {
    _stopTyping();
    _hoverTimer?.cancel();
    _fold();
  }

  void _captured() {
    if (!mounted) return;
    _hoverTimer?.cancel();
    setState(() {
      _tab = IslTab.tasks;
      _mode = _Mode.open;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _add.requestFocus() : null);
  }

  void _hiddenChanged() {
    if (!mounted) return;
    if (DeskIslandHost.hidden.value) {
      _hoverTimer?.cancel();
      _hovering = false;
      _fold();
    }
    setState(() {});
  }

  void _openApp([Task? t, Dest? dest]) {
    if (dest != null) Nav.instance.go(dest);
    if (t != null) Nav.instance.open(t.id);
    DeskIslandHost.showApp();
    _hoverTimer?.cancel();
    if (_mode == _Mode.card) return _dropNotice();
    _fold();
  }


  Subject? get _study => liveNow(AppState.instance, _f, DateTime.now()).map((l) => l.subject).nonNulls.firstOrNull;

  bool _overStudy(Offset? at) => _study != null && at != null && at.dx > MediaQuery.sizeOf(context).width / 2;

  void _dragged() {
    if (!mounted) return;
    final over = DeskIslandHost.drag.value != null;
    if (over && _mode != _Mode.drop) {
      _hoverTimer?.cancel();
      _cardTimer?.cancel();
      _setMode(_Mode.drop);
    } else if (!over && _mode == _Mode.drop) {
      _fold();
    } else {
      setState(() {});
    }
  }

  Future<void> _dropped() async {
    final d = DeskIslandHost.drop.value;
    if (d == null || !mounted) return;
    final study = _overStudy(d.at) ? _study : null;
    final s = AppState.instance;
    final files = <(String, Uint8List)>[];
    var skipped = 0;
    for (final path in d.files) {
      try {
        final f = File(path);
        if (await f.length() > _maxFile) {
          skipped++;
          continue;
        }
        files.add((f.uri.pathSegments.last, await f.readAsBytes()));
      } catch (_) {
        skipped++;
      }
    }
    if (!mounted) return;
    final text = d.text.trim();
    if (files.isEmpty && text.isEmpty) {
      if (skipped > 0) _show(_Notice(id: 'drop', icon: IcF.fileText, title: tr('Couldn\'t take that', 'Eso no puedo cogerlo'), sub: tr('Files up to 25 MB, not folders', 'Archivos de hasta 25 MB, sin carpetas'), life: const Duration(seconds: 5)));
      if (_mode == _Mode.drop) _fold();
      return;
    }
    if (study != null) {
      if (files.isEmpty) files.add(('${text.split('\n').first.characters.take(40)}.txt', Uint8List.fromList(utf8.encode(text))));
      addStudyFiles(study, files);
      _show(_Notice(
        id: 'drop',
        icon: IcF.check,
        tint: Color(study.color),
        title: tr('Saved in ${study.name}', 'Guardado en ${study.name}'),
        sub: files.length == 1 ? files.first.$1 : tr('${files.length} files', '${files.length} archivos'),
        life: const Duration(seconds: 5),
        acts: [
          (tr('Open', 'Abrir'), null, () {
            StudyNav.open = study.id;
            _openApp(null, Dest.study);
          }),
          (tr('Got it', 'Vale'), null, _dropNotice),
        ],
      ));
    } else {
      final Task t;
      if (files.isEmpty) {
        final lines = text.split('\n');
        t = s.addParsed(parseQuick(lines.first.trim().characters.take(200).toString(), DateTime.now(), listNames: [for (final l in s.activeLists) l.name]), context: const Sel.smart(SmartList.today));
        final rest = lines.skip(1).join('\n').trim();
        if (rest.isNotEmpty) s.update(t, (t) => t.notes = rest);
      } else {
        final name = files.first.$1, dot = name.lastIndexOf('.');
        t = s.addParsed(ParsedTask()..title = files.length == 1 ? (dot > 0 ? name.substring(0, dot) : name) : tr('Look at ${files.length} files', 'Mirar ${files.length} archivos'), context: const Sel.smart(SmartList.today));
        for (final (n, bytes) in files) {
          s.attach(t, n, bytes);
        }
      }
      _show(_Notice(
        id: 'drop',
        icon: IcF.check,
        title: t.title,
        sub: tr('Added for today', 'Apuntado para hoy'),
        life: const Duration(seconds: 6),
        acts: [
          (tr('Open', 'Abrir'), null, () => _openApp(t)),
          (tr('Undo', 'Deshacer'), Ic.undo2, () {
            s.trash([t]);
            _dropNotice();
          }),
        ],
      ));
    }
    if (_mode == _Mode.drop) _fold();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.select<FocusController, (bool, bool, FocusPhase, String?, String?, bool)>((f) => (f.running, f.elapsed > 0, f.phase, f.taskId, f.subjectId, f.stopwatch));
    context.watch<Vault>();
    if (DeskIslandHost.hidden.value) return const SizedBox.shrink();
    _pickLive();
    WidgetsBinding.instance.addPostFrameCallback((_) => _retarget());

    final target = _target();
    final main = _main, side = _side, notice = _notice;
    final Widget content = switch (_mode) {
      _Mode.open => IslPanel(
          key: const ValueKey('open'),
          tab: _tab,
          add: _add,
          onTab: (t) => setState(() => _tab = t),
          onTyping: _typingChanged,
          onEscape: _escape,
          onOpen: _openApp,
          onItem: _openItem,
        ),
      _Mode.drop => _DropFace(key: const ValueKey('drop'), study: _study, overStudy: _overStudy(DeskIslandHost.drag.value)),
      _Mode.card when notice != null => _CardFace(key: ValueKey('card-${notice.id}'), notice: notice, more: _notices.length - 1),
      _ => _PillFace(key: ValueKey('pill-${main?.id}'), live: main, s: s),
    };

    return Material(
      type: MaterialType.transparency,
      child: MouseRegion(
        onEnter: (_) => _enter(),
        onExit: (_) => _exit(),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: IslandPainter(_motion, ring: _mode == _Mode.drop ? Dk.lineStrong : null))),
          Positioned.fill(
            child: ClipPath(
              clipper: IslandClip(_motion),
              child: Stack(children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: IslSwap(
                    child: RepaintBoundary(
                      key: content.key,
                      child: SizedBox(
                        width: target.body.width,
                        height: target.body.height,
                        child: switch (_mode) {
                          _Mode.pill => IslHover(onTap: () => _expand(main), focusable: false, press: 1, builder: (_) => content),
                          _Mode.card => IslHover(onTap: notice?.onOpen, focusable: false, press: 1, builder: (_) => content),
                          _ => content,
                        },
                      ),
                    ),
                  ),
                ),
                AnimatedBuilder(
                  animation: _motion.tick,
                  builder: (_, child) {
                    final shape = _motion.shape(MediaQuery.sizeOf(context).width);
                    if (!shape.hasBubble) return const SizedBox.shrink();
                    return Positioned.fromRect(rect: shape.bubbleRect, child: Opacity(opacity: ((shape.bubble - .5) * 2).clamp(0.0, 1.0), child: child));
                  },
                  child: IslHover(
                    onTap: side == null ? null : () => _expand(side),
                    label: side?.title,
                    focusable: false,
                    builder: (_) => IslSwap(align: Alignment.center, child: side == null ? const SizedBox.shrink() : _BubbleFace(key: ValueKey(side.id), live: side)),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _FocusTime extends StatelessWidget {
  const _FocusTime({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final secs = context.select<FocusController, int>((f) => f.stopwatch ? f.elapsed : f.remaining);
    return RepaintBoundary(child: Text(clockOf(secs), style: islText(size, w: FontWeight.w700)));
  }
}

class _PillFace extends StatelessWidget {
  const _PillFace({super.key, required this.live, required this.s});
  final Live? live;
  final AppState s;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final l = live;
    final notch = DeskIslandHost.notch.value;
    final Widget lead, trail;
    final String? title;
    switch (l?.kind) {
      case LiveKind.focus:
        final f = FocusController.instance;
        final tint = f.phase == FocusPhase.work ? Isl.ink(l!.color ?? Isl.text) : Dk.green;
        lead = Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(f.running ? (f.phase == FocusPhase.work || f.stopwatch ? IcF.timer : IcF.coffee) : IcF.pause, size: 15, color: f.running ? tint : Isl.muted),
          const SizedBox(width: Sp.sm),
          const _FocusTime(size: Fs.md),
        ]);
        title = l!.title;
        trail = SizedBox(width: 60, child: Selector<FocusController, double>(selector: (_, f) => f.progress, builder: (_, v, _) => IslDots(v, count: 8, color: f.running ? tint : Isl.muted)));
      case LiveKind.now:
        final m = l!.minutesTo(l.end!, now);
        lead = Icon(l.icon, size: 15, color: Isl.ink(l.color!));
        title = l.title;
        trail = Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 44, child: IslDots(l.progress(now), count: 6, color: Isl.ink(l.color!))),
          const SizedBox(width: Sp.sm),
          Text(shortSpan(m), style: islText(Fs.sm, w: FontWeight.w700)),
        ]);
      case LiveKind.next:
        final m = l!.minutesTo(l.start!, now);
        lead = Icon(l.icon, size: 15, color: Isl.ink(l.color!));
        title = l.sub.isEmpty ? l.title : '${l.title} · ${l.sub}';
        trail = Text(tr('in ${shortSpan(m)}', 'en ${shortSpan(m)}'), style: islText(Fs.sm, w: FontWeight.w700));
      case LiveKind.alert:
        lead = Icon(l!.icon, size: 15, color: Dk.amber);
        title = l.title;
        trail = Text(l.alert == null ? '' : fmtTime(l.alert!.at), style: islText(Fs.sm, color: Isl.muted));
      case null:
        final done = doneToday(s);
        final today = dateOnly(now);
        final left = todayTasks(s, now).length + habitsToday(s).where((h) => !h.doneOn(today)).length;
        final all = left == 0 && done > 0;
        lead = Text(fmtTime(now), style: islText(Fs.sm, w: FontWeight.w700));
        title = toBeginningOfSentenceCase(DateFormat('EEE d', Lang.code).format(now));
        trail = IslRing(
          value: left + done == 0 ? 0 : done / (left + done),
          color: all ? Dk.green : Isl.text,
          size: 22,
          stroke: 2.4,
          child: all ? MTick(size: 12, color: Dk.green, stroke: 2.2) : Text('$left', textScaler: TextScaler.noScaling, style: islText(Fs.micro, w: FontWeight.w700)),
        );
    }
    return Padding(
      padding: EdgeInsets.only(left: 14, right: l == null ? 8 : 14),
      child: Row(children: [
        lead,
        const SizedBox(width: Sp.sm + 2),
        if (notch > 0)
          const Spacer()
        else
          Expanded(child: Text(title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, color: l == null ? Isl.muted : Dk.text2, w: FontWeight.w500))),
        const SizedBox(width: Sp.sm + 2),
        trail,
      ]),
    );
  }
}

class _BubbleFace extends StatelessWidget {
  const _BubbleFace({super.key, required this.live});
  final Live live;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final l = live;
    final tint = Isl.ink(l.color ?? Isl.text);
    Widget ring(double v, int n) => IslRing(value: v, color: tint, size: 24, stroke: 2.4, child: Text('$n', textScaler: TextScaler.noScaling, style: islText(Fs.micro, w: FontWeight.w700)));
    return Center(
      child: switch (l.kind) {
        LiveKind.focus => Selector<FocusController, (double, int)>(
            selector: (_, f) => (f.progress, ((f.stopwatch ? f.elapsed : f.remaining) / 60).ceil()),
            builder: (_, v, _) => ring(v.$1, v.$2),
          ),
        LiveKind.now => ring(l.progress(now), l.minutesTo(l.end!, now)),
        LiveKind.next => Row(mainAxisSize: MainAxisSize.min, children: [
            IslDot(l.color!, size: 6),
            const SizedBox(width: 5),
            Text('${l.minutesTo(l.start!, now)}', textScaler: TextScaler.noScaling, style: islText(Fs.sm, w: FontWeight.w700)),
          ]),
        LiveKind.alert => const Icon(IcF.bell, size: 15, color: Dk.amber),
      },
    );
  }
}

class _CardFace extends StatelessWidget {
  const _CardFace({super.key, required this.notice, required this.more});
  final _Notice notice;
  final int more;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          SizedBox(
            height: 38,
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(color: Dk.s4, shape: BoxShape.circle),
                child: Icon(n.icon, size: 18, color: n.tint == null ? Isl.text : Isl.ink(n.tint!)),
              ),
              const SizedBox(width: Sp.md),
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.md, h: 1.25)),
                  if (n.sub.isNotEmpty) Text(n.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.xs, color: Isl.muted, w: FontWeight.w500, h: 1.3)),
                ]),
              ),
              if (more > 0) ...[
                const SizedBox(width: Sp.sm),
                Text(tr('$more more', '$more más'), style: islText(Fs.xs, color: Isl.muted)),
              ],
            ]),
          ),
          if (n.acts.isNotEmpty) ...[
            const SizedBox(height: Sp.md),
            Row(children: [
              for (final (i, a) in n.acts.indexed) ...[
                if (i > 0) const SizedBox(width: Sp.sm),
                Expanded(child: IslBtn(a.$1, icon: a.$2, onTap: a.$3, filled: i == 0)),
              ],
            ]),
          ],
        ]),
      ),
    );
  }
}

class _DropFace extends StatelessWidget {
  const _DropFace({super.key, required this.study, required this.overStudy});
  final Subject? study;
  final bool overStudy;

  @override
  Widget build(BuildContext context) {
    Widget spot(IconData icon, Color tint, String title, String sub, bool on) => Expanded(
          child: AnimatedContainer(
            duration: Mo.fast,
            decoration: BoxDecoration(color: on ? Dk.s7 : Dk.s1, borderRadius: BorderRadius.circular(21)),
            padding: const EdgeInsets.symmetric(horizontal: Sp.md),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 20, color: on ? tint : Isl.muted),
              const SizedBox(height: 6),
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.sm, color: on ? Isl.text : Dk.text2)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: islText(Fs.xs, color: Isl.muted, w: FontWeight.w500)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        spot(IcF.squareCheck, Isl.text, tr('For today', 'Para hoy'), tr('As a task', 'Como tarea'), !overStudy),
        if (study case final x?) ...[
          const SizedBox(width: Sp.sm),
          spot(IcF.notebook, Isl.ink(Color(x.color)), x.name, tr('As material', 'Como material'), overStudy),
        ],
      ]),
    );
  }
}
