import 'dart:math';
import 'dart:ui';

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/material.dart';
import '../ui/focus/focus_faces.dart' show editFocusLook;
import '../ui/color_picker.dart' show pickColorSq;
import '../ui/pickers.dart' show pickDateSq;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../data/models.dart' show Task;
import '../ui/dust.dart' show dissolve;
import '../ui/board/board_view.dart';
import '../ui/calendar/calendar_view.dart';
import '../ui/common.dart';
import '../ui/countdowns/countdowns_view.dart';
import '../ui/focus/focus_view.dart';
import '../ui/habits/habits_view.dart';
import '../ui/matrix/matrix_view.dart';
import '../ui/search/command_palette.dart';
import '../ui/settings/settings_view.dart';
import '../ui/stats/stats_view.dart';
import '../ui/tasks/task_detail.dart';
import '../ui/tasks/tasks_view.dart';
import '../ui/today/inbox_panel.dart';
import '../ui/today/today_view.dart';
import '../ui/today/upcoming_view.dart';
import 'nav.dart';
import 'rail.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'native/win_native.dart';
import 'wallpaper.dart';
import 'dock.dart';
import '../ui/lock.dart';
import '../ui/glyph.dart';
import '../ui/shortcuts_help.dart';
import '../data/vault.dart';
import '../ui/lists/filter_dialog.dart';
import '../ui/lists/list_dialogs.dart';
import '../ui/review/day_review.dart';
import '../ui/tasks/due_picker.dart';
import '../ui/tasks/task_actions.dart';
import '../ui/tasks/task_extras.dart';
import 'icons.dart';
import 'topbar.dart';
import '../ui/home/home_view.dart';
import '../ui/kit.dart';
import '../ui/notes/notes_view.dart';
import '../ui/canvas/canvas_view.dart';
import '../ui/study/study_view.dart';
import '../ui/files/files_view.dart';
import '../ui/ai/ai_view.dart';
import 'native/drag_zone.dart';
import '../mobile/m_kit.dart';
import '../mobile/m_menu.dart';
import '../mobile/m_today.dart';
import '../mobile/m_upcoming.dart';
import '../mobile/m_quick.dart';
import 'lang.dart';
import '../ui/library/library_view.dart';
import 'split_view.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  static bool debugPalette = false;

  static bool debugMore = false;

  static String? debugDialog;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _mainKey = GlobalKey(debugLabel: 'main');
  Dest _lastDest = Nav.instance.dest;
  bool _sideways = true;
  bool _forward = true;
  final _scaffold = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false;
  final _rootFocus = FocusNode(debugLabel: 'root');

  @override
  void initState() {
    super.initState();
    Nav.instance.quickAddRequest.addListener(_newTaskSoon);
    HardwareKeyboard.instance.addHandler(_globalKey);
    if (Shell.debugPalette) {
      Shell.debugPalette = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showCommandPalette(context);
      });
    }
    final dlg = Shell.debugDialog;
    if (dlg != null) {
      Shell.debugDialog = null;
      Future.delayed(const Duration(milliseconds: 1500), () {
        if (!mounted) return;
        final s = AppState.instance;
        final l = s.activeLists.firstOrNull;
        switch (dlg) {
          case 'list':
            l == null ? newListDialog(context) : editListDialog(context, l);
          case 'quick':
            showMQuickAdd(context, const Sel.smart(SmartList.today));
          case 'newlist':
            newListDialog(context);
          case 'filter':
            filterDialog(context);
          case 'due':
            pickDue(context, due: DateTime.now(), hasTime: true, duration: 30);
          case 'reminder':
            pickReminder(context, allDay: false);
          case 'pick':
            pickTask(context);
          case 'review':
            showDayReview(context);
          case 'icons':
            pickIcon(context, items: [for (final e in glyphs.entries) (e.key, e.value)]);
          case 'keys':
            showShortcuts(context);
          case 'focuslook':
            editFocusLook(context);
          case 'color':
            pickColorSq(context, 0xFFE2C98F);
          case 'habitstats':
            showHabitStats(context);
          case 'date':
            pickDateSq(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100));
        }
      });
    }
  }

  bool get _editing {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _newTaskSoon() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _newTask();
      });

  void _newTask() {
    final nav = Nav.instance;
    if (nav.dest != Dest.tasks && nav.dest != Dest.today) nav.go(Dest.today);
    if (nav.wide) {
      WidgetsBinding.instance.addPostFrameCallback((_) => nav.quickAddFocus.requestFocus());
    } else {
      showMQuickAdd(context, nav.dest == Dest.today ? const Sel.smart(SmartList.today) : nav.sel);
    }
  }

  bool _globalKey(KeyEvent e) {
    if (e is! KeyDownEvent || !mounted || Nav.instance.dest == Dest.canvas) return false;
    final kb = HardwareKeyboard.instance;
    if ((kb.isControlPressed || kb.isMetaPressed) && !kb.isShiftPressed && !kb.isAltPressed && e.logicalKey == LogicalKeyboardKey.keyK) {
      showCommandPalette(context);
      return true;
    }
    return false;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final nav = Nav.instance;
    final s = AppState.instance;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final k = e.logicalKey;
    if (ctrl && k == LogicalKeyboardKey.keyT) {
      nav.newTab();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyW) {
      nav.closeTab(nav.tab);
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyL && AppLock.instance.enabled) {
      AppLock.instance.lock();
      return KeyEventResult.handled;
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    if (ctrl && k == LogicalKeyboardKey.keyS) {
      flushSaves();
      AppState.instance.flushDisk();
      Vault.instance.flushDisk();
      toast(context, tr('Saved', 'Guardado'));
      return KeyEventResult.handled;
    }
    if ((ctrl && k == LogicalKeyboardKey.slash) || k == LogicalKeyboardKey.f1) {
      showShortcuts(context);
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.comma) {
      nav.go(Dest.settings);
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.tab) {
      if (nav.tabs.length > 1) nav.switchTab((nav.tab + (shift ? -1 : 1)) % nav.tabs.length);
      return KeyEventResult.handled;
    }
    if (alt && k == LogicalKeyboardKey.arrowLeft && !_editing) {
      if (nav.canBack) nav.back();
      return KeyEventResult.handled;
    }
    if (alt && k == LogicalKeyboardKey.arrowRight && !_editing) {
      if (nav.canForward) nav.forward();
      return KeyEventResult.handled;
    }
    if (ctrl && shift && k == LogicalKeyboardKey.backslash) {
      if (nav.wide) toggleSplit(context);
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.backslash) {
      nav.toggleSidebar();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.period) {
      nav.togglePanel();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyJ) {
      nav.right == 'ai' && nav.sidePanel ? nav.setRight('ai') : nav.showRight('ai');
      return KeyEventResult.handled;
    }
    if (ctrl && shift && k == LogicalKeyboardKey.keyN) {
      nav.go(Dest.notes);
      NoteNav.instance.openNote(null);
      return KeyEventResult.handled;
    }
    if (ctrl && !shift && k == LogicalKeyboardKey.keyN) {
      _newTask();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyF && !_editing) {
      showCommandPalette(context);
      return KeyEventResult.handled;
    }
    if (ctrl && (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd || k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract || k == LogicalKeyboardKey.digit0 || k == LogicalKeyboardKey.numpad0)) {
      final cur = s.setting<double>('textScale', 1.0);
      final next = k == LogicalKeyboardKey.digit0 || k == LogicalKeyboardKey.numpad0
          ? 1.0
          : (cur + (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract ? -.05 : .05)).clamp(.8, 1.4);
      s.setSetting('textScale', double.parse(next.toStringAsFixed(2)));
      toast(context, tr('Text at ${(next * 100).round()}%', 'Texto al ${(next * 100).round()} %'));
      return KeyEventResult.handled;
    }
    if (_editing) {
      if (k == LogicalKeyboardKey.escape) {
        FocusManager.instance.primaryFocus?.unfocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!ctrl && k == LogicalKeyboardKey.space && nav.dest == Dest.focus) {
      final f = FocusController.instance;
      f.running ? f.pause() : f.start();
      return KeyEventResult.handled;
    }
    if ((ctrl && HardwareKeyboard.instance.isShiftPressed && k == LogicalKeyboardKey.keyZ) || (ctrl && k == LogicalKeyboardKey.keyY)) {
      final label = s.redoLabel;
      if (s.redo()) toast(context, 'Rehecho: $label');
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      final label = s.undoLabel;
      if (s.undo()) toast(context, tr('Undone: $label', 'Deshecho: $label'));
      return KeyEventResult.handled;
    }
    if (!ctrl && k == LogicalKeyboardKey.keyN) {
      _newTask();
      return KeyEventResult.handled;
    }
    if (!ctrl && k == LogicalKeyboardKey.delete && nav.selecting) {
      final list = [for (final id in nav.selected) s.tasks[id]].whereType<Task>().toList();
      nav.clearSelection();
      if (list.isNotEmpty) {
        dissolve(context, list);
        toast(context, list.length == 1 ? tr('Moved to trash', 'A la papelera') : tr('${list.length} moved to trash', '${list.length} a la papelera'));
      }
      return KeyEventResult.handled;
    }
    if (ctrl && (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter)) {
      final ids = nav.selecting ? nav.selected.toList() : [?nav.openTask];
      final list = [for (final id in ids) s.tasks[id]].whereType<Task>().where((t) => t.isOpen).toList();
      if (list.isEmpty) return KeyEventResult.ignored;
      for (final t in list) {
        s.complete(t);
      }
      if (nav.selecting) nav.clearSelection();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape) {
      if (nav.selecting) {
        nav.clearSelection();
      } else if (nav.openTask != null) {
        nav.open(null);
      }
      return KeyEventResult.handled;
    }
    if (ctrl) {
      final map = {
        LogicalKeyboardKey.digit1: () =>
            nav.select(const Sel.smart(SmartList.today)),
        LogicalKeyboardKey.digit2: () =>
            nav.select(const Sel.smart(SmartList.tomorrow)),
        LogicalKeyboardKey.digit3: () =>
            nav.select(const Sel.smart(SmartList.week)),
        LogicalKeyboardKey.digit4: () => nav.go(Dest.calendar),
        LogicalKeyboardKey.digit5: () => nav.go(Dest.matrix),
        LogicalKeyboardKey.digit6: () => nav.go(Dest.habits),
        LogicalKeyboardKey.digit7: () => nav.go(Dest.focus),
        LogicalKeyboardKey.digit8: () => nav.go(Dest.notes),
        LogicalKeyboardKey.digit9: () => nav.go(Dest.study),
      };
      final f = map[k];
      if (f != null) {
        f();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    Nav.instance.quickAddRequest.removeListener(_newTaskSoon);
    HardwareKeyboard.instance.removeHandler(_globalKey);
    _rootFocus.dispose();
    super.dispose();
  }

  Widget _page(Dest d, VoidCallback? menu) => switch (d) {
    Dest.home => menu != null ? MToday(onMenu: menu) : HomeView(onMenu: menu),
    Dest.today => menu != null ? MToday(onMenu: menu) : TodayView(onMenu: menu),
    Dest.upcoming => menu != null ? MUpcoming(onMenu: menu) : UpcomingView(onMenu: menu),
    Dest.tasks => TasksView(onMenu: menu),
    Dest.calendar => CalendarView(onMenu: menu),
    Dest.matrix => MatrixView(onMenu: menu),
    Dest.habits => HabitsView(onMenu: menu),
    Dest.focus => FocusView(onMenu: menu),
    Dest.countdowns => CountdownsView(onMenu: menu),
    Dest.stats => StatsView(onMenu: menu),
    Dest.settings => SettingsView(onMenu: menu),
    Dest.personalize => SettingsView(key: const ValueKey('apariencia'), onMenu: menu, initial: 'apariencia'),
    Dest.notes => NotesView(onMenu: menu),
    Dest.canvas => CanvasView(onMenu: menu),
    Dest.study => StudyView(onMenu: menu),
    Dest.files => FilesView(onMenu: menu),
    Dest.ai => AiView(onMenu: menu),
    Dest.board => BoardView(onMenu: menu),
    Dest.library => LibraryView(onMenu: menu),
  };

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    if (nav.dest != _lastDest) {
      final tabs = dockTabs(AppState.instance);
      final from = tabs.indexOf(_lastDest), to = tabs.indexOf(nav.dest);
      _sideways = from >= 0 && to >= 0;
      _forward = _sideways ? to > from : nav.dest != Dest.today;
      _lastDest = nav.dest;
    }
    context.select<AppState, String>((s) => s.setting<String>('offDests', ''));
    final tq = Tq.of(context);
    final plat = Theme.of(context).platform;
    final touch = plat == TargetPlatform.android || plat == TargetPlatform.iOS;
    final root = destOn(Dest.home) && nav.wide ? Dest.home : Dest.today;
    final canPop = !touch || (!_drawerOpen && nav.layers.isEmpty && !nav.selecting && nav.openTask == null && nav.dest == root);
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_drawerOpen) {
          _scaffold.currentState?.closeDrawer();
        } else if (nav.selecting) {
          nav.clearSelection();
        } else if (nav.popLayer()) {
        } else if (nav.openTask != null) {
          nav.open(null);
        } else if (nav.canBack) {
          nav.back();
        } else {
          nav.goRoot(root);
        }
      },
      child: Focus(
      focusNode: _rootFocus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900;
          nav.wide = wide;
          final current = ValueKey(nav.dest);
          final sideways = _sideways;
          final dir = _forward ? 1.0 : -1.0;
          final content = AnimatedSwitcher(
            duration: wide ? Mo.page : const Duration(milliseconds: 380),
            reverseDuration: wide ? Mo.page : const Duration(milliseconds: 380),
            switchInCurve: wide ? Curves.linear : const Interval(.3, 1, curve: Mo.enter),
            switchOutCurve: wide ? Curves.linear : const Interval(.7, 1, curve: Mo.exit),
            layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
            transitionBuilder: (child, a) {
              final incoming = child.key == current;
              if (!wide) {
                return AnimatedBuilder(
                  animation: a,
                  child: child,
                  builder: (_, inner) {
                    final v = a.value.clamp(0.0, 1.0);
                    final away = 1 - v;
                    final shift = sideways ? Offset((incoming ? 26 : -18) * dir * away, 0) : Offset(0, incoming ? 22 * dir * away : -8 * dir * away);
                    return Opacity(
                      opacity: v,
                      child: Transform.translate(
                        offset: shift,
                        child: Transform.scale(scale: incoming ? 1 + .03 * away : 1 - .04 * away, child: RepaintBoundary(child: inner)),
                      ),
                    );
                  },
                );
              }
              if (!incoming) {
                return FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(.55, 1, curve: Mo.enter)), child: child);
              }
              final c = CurvedAnimation(parent: a, curve: Interval(.25, 1, curve: wide ? Mo.ease : MMo.ease));
              return FadeTransition(
                opacity: c,
                child: AnimatedBuilder(
                  animation: c,
                  child: child,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, (1 - c.value) * (wide ? 8 : 14)),
                    child: wide ? child : Transform.scale(scale: .98 + .02 * c.value, child: child),
                  ),
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey(nav.dest),
              child: _page(
                nav.dest,
                wide ? null : () => _scaffold.currentState?.openDrawer(),
              ),
            ),
          );
          // Vista dividida: solo en escritorio y si caben las dos con holgura; si no, se ve solo la principal.
          final splitD = nav.split;
          // Con la llave global, abrir o cerrar la vista dividida no reinicia la sección principal.
          final main = KeyedSubtree(key: _mainKey, child: content);
          Widget body = main;
          if (wide && splitD != null && splitD != nav.dest && destOn(splitD)) {
            body = LayoutBuilder(builder: (context, cc) => cc.maxWidth < SplitView.minWidth
                ? main
                : SplitView(main: main, sideDest: splitD, side: _page(splitD, null)));
          }
          if (wide &&
              context.select<AppState, dynamic>((s) => s.setting('layout', 'studio')) ==
                  'studio') {
            final detail = nav.openTask != null;
            final ai = nav.right == 'ai' && destOn(Dest.ai);
            final panelW = ai
                ? (c.maxWidth > 1500 ? 420.0 : 380.0)
                : (c.maxWidth > 1400 ? 360.0 : 330.0);
            final panelOn = (detail || nav.rightShown) && c.maxWidth >= 1000;
            final listW = (c.maxWidth > 1300 ? 260.0 : 240.0) * (c.maxWidth >= 1300 ? textScale.clamp(1.0, 1.2) : 1.0);
            final sideOn = nav.sidebar && nav.hasSidebar;
            final wp = context.watch<Wallpaper>();
            final glassy = wp.active;
            final flat = context.select<AppState, dynamic>((s) => s.setting('frame', 'cards')) == 'flat';
            final double gap = flat ? 0 : 8;
            final double cardR = flat ? 0 : context.select<AppState, dynamic>((s) => s.setting('cornerRadius', 20.0)).clamp(R.md, 26.0);
            final sideColor = flat ? Tq.of(context).bg : kPanel;
            final Widget rightChild = detail
                ? TaskDetail(
                    key: ValueKey(nav.openTask),
                    id: nav.openTask!,
                    onClose: () => nav.open(null),
                  )
                : ai && nav.dest != Dest.ai
                ? const AiView(key: ValueKey('ai'), compact: true)
                : const InboxPanel(key: ValueKey('inbox'));
            return Scaffold(
              key: _scaffold,
              backgroundColor: glassy ? Colors.transparent : kBackdrop,
              body: Row(
                children: [
                  const Rail(),
                  Expanded(
                    child: Column(
                      children: [
                        const AutoTopBar(),
                        Expanded(
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
                                curve: Mo.enter,
                                width: sideOn ? listW : 0,
                                child: ClipRect(
                                  child: OverflowBox(
                                    alignment: Alignment.centerLeft,
                                    minWidth: listW,
                                    maxWidth: listW,
                                    child: FrameSlot(
                                      padding: EdgeInsets.fromLTRB(0, 0, gap, gap),
                                      r: cardR,
                                      child: CardFrame(
                                        r: cardR,
                                        rim: !flat,
                                        color: glassy ? Colors.transparent : sideColor,
                                        child: cardFill(wp, const ListsPanel()),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: FrameSlot(
                                  padding: EdgeInsets.only(bottom: gap),
                                  r: cardR,
                                  child: CardFrame(
                                    r: cardR,
                                    rim: !flat,
                                    color: glassy ? Colors.transparent : kContent,
                                    child: flat
                                        ? DecoratedBox(
                                            position: DecorationPosition.foreground,
                                            decoration: BoxDecoration(
                                              border: Border(
                                                left: BorderSide(color: sideOn ? C.line : Colors.transparent),
                                                right: BorderSide(color: panelOn ? C.line : Colors.transparent),
                                              ),
                                            ),
                                            child: cardFill(wp, Material(type: MaterialType.transparency, child: body)),
                                          )
                                        : cardFill(wp, Material(type: MaterialType.transparency, child: body)),
                                  ),
                                ),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
                                curve: Mo.enter,
                                width: panelOn ? panelW + gap : 0,
                                child: ClipRect(
                                  child: OverflowBox(
                                    alignment: Alignment.centerLeft,
                                    minWidth: panelW + gap,
                                    maxWidth: panelW + gap,
                                    child: FrameSlot(
                                      padding: EdgeInsets.fromLTRB(gap, 0, 0, gap),
                                      r: cardR,
                                      child: CardFrame(
                                        r: cardR,
                                        rim: !flat,
                                        color: glassy ? Colors.transparent : sideColor,
                                        child: cardFill(
                                          wp,
                                          Material(
                                            type: MaterialType.transparency,
                                            child: AnimatedSwitcher(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              transitionBuilder: (child, a) =>
                                                  FadeTransition(
                                                    opacity: a,
                                                    child: child,
                                                  ),
                                              child: rightChild,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              if (!flat) const SizedBox(width: 8, height: double.infinity, child: ColoredBox(color: kBackdrop)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }
          if (wide) {
            final panelW = c.maxWidth > 1400 ? 400.0 : 360.0;
            final detail = nav.openTask != null;
            final panelOn = (detail || (nav.sidePanel && nav.rightShown)) && c.maxWidth >= 1100;
            final sideW = context.select<AppState, dynamic>((s) => s.setting('sideWidth', 264.0));
            final right =
                context.select<AppState, dynamic>((s) => s.setting('sideSide', 'left')) ==
                'right';
            return Scaffold(
              key: _scaffold,
              backgroundColor: tq.chrome,
              body: SafeArea(
                child: Column(
                  children: [
                    const AutoTopBar(),
                    Expanded(
                      child: Row(
                        children: right
                            ? [
                                const SizedBox(width: 8),
                                AnimatedContainer(
                                  duration: springMs,
                                  curve: spring,
                                  width: panelOn ? panelW + 8 : 0,
                                  child: ClipRect(
                                    child: OverflowBox(
                                      alignment: Alignment.centerLeft,
                                      minWidth: panelW + 8,
                                      maxWidth: panelW + 8,
                                      child: Padding(
                                        padding: right
                                            ? const EdgeInsets.only(right: 8)
                                            : const EdgeInsets.only(left: 8),
                                        child: Paper(
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 280,
                                            ),
                                            switchInCurve: spring,
                                            transitionBuilder: (child, a) =>
                                                FadeTransition(
                                                  opacity: a,
                                                  child: SlideTransition(
                                                    position: Tween(
                                                      begin: const Offset(
                                                        .04,
                                                        0,
                                                      ),
                                                      end: Offset.zero,
                                                    ).animate(a),
                                                    child: child,
                                                  ),
                                                ),
                                            child: detail
                                                ? TaskDetail(
                                                    key: ValueKey(nav.openTask),
                                                    id: nav.openTask!,
                                                    onClose: () =>
                                                        nav.open(null),
                                                  )
                                                : nav.right == 'ai' && destOn(Dest.ai) && nav.dest != Dest.ai
                                                ? const AiView(key: ValueKey('ai'), compact: true)
                                                : const InboxPanel(
                                                    key: ValueKey('inbox'),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(child: Paper(child: body)),
                                AnimatedContainer(
                                  duration: springMs,
                                  curve: spring,
                                  width: nav.sidebar ? sideW : 64,
                                  child: ClipRect(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 260,
                                      ),
                                      child: nav.sidebar
                                          ? OverflowBox(
                                              key: const ValueKey('full'),
                                              alignment: right
                                                  ? Alignment.centerRight
                                                  : Alignment.centerLeft,
                                              minWidth: sideW,
                                              maxWidth: sideW,
                                              child: const Sidebar(),
                                            )
                                          : const SideRail(
                                              key: ValueKey('rail'),
                                            ),
                                    ),
                                  ),
                                ),
                              ]
                            : [
                                AnimatedContainer(
                                  duration: springMs,
                                  curve: spring,
                                  width: nav.sidebar ? sideW : 64,
                                  child: ClipRect(
                                    child: AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 260,
                                      ),
                                      child: nav.sidebar
                                          ? OverflowBox(
                                              key: const ValueKey('full'),
                                              alignment: right
                                                  ? Alignment.centerRight
                                                  : Alignment.centerLeft,
                                              minWidth: sideW,
                                              maxWidth: sideW,
                                              child: const Sidebar(),
                                            )
                                          : const SideRail(
                                              key: ValueKey('rail'),
                                            ),
                                    ),
                                  ),
                                ),
                                Expanded(child: Paper(child: body)),
                                AnimatedContainer(
                                  duration: springMs,
                                  curve: spring,
                                  width: panelOn ? panelW + 8 : 0,
                                  child: ClipRect(
                                    child: OverflowBox(
                                      alignment: Alignment.centerLeft,
                                      minWidth: panelW + 8,
                                      maxWidth: panelW + 8,
                                      child: Padding(
                                        padding: right
                                            ? const EdgeInsets.only(right: 8)
                                            : const EdgeInsets.only(left: 8),
                                        child: Paper(
                                          child: AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 280,
                                            ),
                                            switchInCurve: spring,
                                            transitionBuilder: (child, a) =>
                                                FadeTransition(
                                                  opacity: a,
                                                  child: SlideTransition(
                                                    position: Tween(
                                                      begin: const Offset(
                                                        .04,
                                                        0,
                                                      ),
                                                      end: Offset.zero,
                                                    ).animate(a),
                                                    child: child,
                                                  ),
                                                ),
                                            child: detail
                                                ? TaskDetail(
                                                    key: ValueKey(nav.openTask),
                                                    id: nav.openTask!,
                                                    onClose: () =>
                                                        nav.open(null),
                                                  )
                                                : nav.right == 'ai' && destOn(Dest.ai) && nav.dest != Dest.ai
                                                ? const AiView(key: ValueKey('ai'), compact: true)
                                                : const InboxPanel(
                                                    key: ValueKey('inbox'),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            );
          }
          if (nav.openTask != null) {
            final id = nav.openTask!;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || nav.wide || nav.openTask != id) return;
              nav.openTask = null;
              final t = context.read<AppState>().tasks[id];
              if (t != null) openTask(context, t);
            });
          }
          if (Shell.debugMore) {
            Shell.debugMore = false;
            WidgetsBinding.instance.addPostFrameCallback((_) => _scaffold.currentState?.openDrawer());
          }
          if (nav.dest == Dest.home) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !nav.wide && nav.dest == Dest.home) nav.goRoot(Dest.today);
            });
          }
          return Scaffold(
            key: _scaffold,
            backgroundColor: M.bg,
            drawerScrimColor: Colors.black.withValues(alpha: .55),
            onDrawerChanged: (o) => setState(() => _drawerOpen = o),
            drawer: Drawer(
              width: min(340, c.maxWidth * .88),
              backgroundColor: M.bg,
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.horizontal(right: Radius.circular(28))),
              clipBehavior: Clip.antiAlias,
              child: MobileMenu(onClose: () => _scaffold.currentState?.closeDrawer()),
            ),
            body: Dock(
              selection: const SelectionBar(),
              fab: const {Dest.settings, Dest.personalize}.contains(nav.dest) && nav.fab == null ? null : _DockAdd(
                onTap: () => nav.fab != null ? nav.fab!() : showMQuickAdd(
                  context,
                  nav.dest == Dest.today ? const Sel.smart(SmartList.today) : (nav.dest == Dest.tasks ? nav.sel : const Sel.smart(SmartList.inbox)),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Material(type: MaterialType.transparency, child: content),
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

class Paper extends StatelessWidget {
  const Paper({super.key, required this.child, this.radiusOverride});
  final Widget child;
  final BorderRadius? radiusOverride;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    final wp = context.watch<Wallpaper>();
    final radius =
        radiusOverride ??
        BorderRadius.circular(
          context.select<AppState, dynamic>((s) => s.setting('cornerRadius', 20.0)),
        );
    if (!wp.active) {
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: tq.bg,
          borderRadius: radius,
          border: Border.all(color: tq.line),
        ),
        child: Material(type: MaterialType.transparency, child: child),
      );
    }
    final shell = Stack(
      fit: StackFit.expand,
      children: [
        if (wp.hasImage) const Backdrop(),
        if (wp.blur > 0 && wp.hasImage)
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: wp.blur, sigmaY: wp.blur),
            child: const SizedBox.expand(),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: max(.5, wp.panelDim * .9)),
                Colors.black.withValues(alpha: max(.56, wp.panelDim)),
                Colors.black.withValues(alpha: min(.95, max(.64, wp.panelDim * 1.25))),
              ],
            ),
          ),
        ),
        Material(type: MaterialType.transparency, child: child),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: Colors.white.withValues(alpha: .16)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [
                  Colors.white.withValues(alpha: .05),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ],
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x55000000),
            blurRadius: 30,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(borderRadius: radius, child: shell),
    );
  }
}

class WindowDots extends StatelessWidget {
  const WindowDots({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class WindowControls extends StatefulWidget {
  const WindowControls({super.key});

  @override
  State<WindowControls> createState() => _WindowControlsState();
}

class _WindowControlsState extends State<WindowControls> {
  bool _near = false;

  @override
  Widget build(BuildContext context) {
    if (!Wallpaper.instance.ownTitleBar) {
      return const SizedBox.shrink();
    }
    Widget b(IconData i, VoidCallback onTap, {bool danger = false}) =>
        _WinBtn(icon: i, onTap: onTap, danger: danger);
    return MouseRegion(
      onEnter: (_) => setState(() => _near = true),
      onExit: (_) => setState(() => _near = false),
      opaque: false,
      child: SizedBox(
        width: 170,
        height: 46,
        child: Align(
          alignment: Alignment.topRight,
          child: AnimatedOpacity(
            opacity: _near ? 1 : 0,
            duration: Duration(milliseconds: _near ? 160 : 420),
            curve: Mo.enter,
            child: AnimatedSlide(
              offset: _near ? Offset.zero : const Offset(0, -.25),
              duration: const Duration(milliseconds: 420),
              curve: springBouncy,
              child: Container(
                margin: const EdgeInsets.fromLTRB(0, 8, 10, 0),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xE61B1B1B),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white.withValues(alpha: .1)),
                  boxShadow: const [
                    BoxShadow(color: Color(0x88000000), blurRadius: 18),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    b(Ic.minus, NativeWindow.minimize),
                    b(Ic.square, NativeWindow.toggleMaximize),
                    b(Ic.x, NativeWindow.close, danger: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WinBtn extends StatefulWidget {
  const _WinBtn({required this.icon, required this.onTap, this.danger = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  @override
  State<_WinBtn> createState() => _WinBtnState();
}

class _WinBtnState extends State<_WinBtn> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 34,
        height: 28,
        decoration: BoxDecoration(
          color: _h
              ? (widget.danger
                    ? C.red
                    : Colors.white.withValues(alpha: .1))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(
          widget.icon,
          size: 14,
          color: Colors.white.withValues(alpha: _h ? 1 : .7),
        ),
      ),
    ),
  );
}

class DragArea extends StatelessWidget {
  const DragArea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!hasNativeWindow) return child;
    return Stack(children: [
      const Positioned.fill(child: WindowDragListener(child: SizedBox.expand())),
      child,
    ]);
  }
}

class TopBar extends StatelessWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final tq = Tq.of(context);
    Widget round(
      IconData icon,
      String tip,
      VoidCallback? onTap, {
      bool on = false,
    }) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Tooltip(
        message: tip,
        child: Pressable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: springMs,
            curve: spring,
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: on ? tq.chromeText : tq.chromeItem,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 17,
              color: on
                  ? (tq.chromeText.computeLuminance() > .5
                        ? Colors.black
                        : Colors.white)
                  : (onTap == null
                        ? tq.chromeMuted.withValues(alpha: .4)
                        : tq.chromeText),
            ),
          ),
        ),
      ),
    );
    return Container(
      height: 56,
      decoration: tq.glass && !tq.sysGlass
          ? BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: .5),
                  Colors.black.withValues(alpha: .25),
                ],
              ),
            )
          : null,
      child: Row(
        children: [
          const SizedBox(width: 14),
          round(Ic.panelLeft, tr('Sidebar', 'Barra lateral'), nav.toggleSidebar),
          round(Ic.squarePen, tr('New task (N)', 'Nueva tarea (N)'), () {
            if (nav.dest != Dest.today && nav.dest != Dest.tasks) {
              nav.go(Dest.today);
            }
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => nav.quickAddFocus.requestFocus(),
            );
          }),
          round(Ic.chevronLeft, tr('Back', 'Atrás'), nav.canBack ? nav.back : null),
          round(
            Ic.chevronRight,
            tr('Forward', 'Adelante'),
            nav.canForward ? nav.forward : null,
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Pressable(
                  scale: .99,
                  onTap: () => showCommandPalette(context),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: tq.glass && !tq.sysGlass
                          ? Colors.black.withValues(alpha: .32)
                          : tq.chromeItem,
                      borderRadius: BorderRadius.circular(20),
                      border: tq.glass && !tq.sysGlass
                          ? Border.all(
                              color: Colors.white.withValues(alpha: .12),
                            )
                          : null,
                    ),
                    child: Row(
                      children: [
                        Icon(Ic.search, size: 16, color: tq.chromeMuted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr('Search or create anything…', 'Buscar o crear lo que sea…'),
                            style: TextStyle(
                              color: tq.chromeMuted,
                              fontSize: Fs.md,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Ctrl K',
                            style: TextStyle(
                              color: tq.chromeMuted,
                              fontSize: Fs.xxs,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          round(
            Ic.timer,
            'Focus',
            () => nav.go(Dest.focus),
            on: nav.dest == Dest.focus,
          ),
          round(
            Ic.calendarDays,
            tr('Calendar', 'Calendario'),
            () => nav.go(Dest.calendar),
            on: nav.dest == Dest.calendar,
          ),
          round(
            Ic.panelRight,
            tr('Right panel', 'Panel derecho'),
            nav.togglePanel,
            on: nav.sidePanel && nav.rightShown,
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _DockAdd extends StatefulWidget {
  const _DockAdd({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_DockAdd> createState() => _DockAddState();
}

class _DockAddState extends State<_DockAdd> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('New task', 'Nueva tarea'),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) {
            setState(() => _down = false);
            HapticFeedback.selectionClick();
            widget.onTap();
          },
          child: AnimatedScale(
            scale: _down ? .94 : 1,
            duration: const Duration(milliseconds: 140),
            curve: const Cubic(0.23, 1, 0.32, 1),
            child: Builder(builder: (context) {
              final a = Tq.of(context).accent;
              return DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: a,
                  boxShadow: [
                    BoxShadow(color: a.withValues(alpha: .22), blurRadius: 24, offset: const Offset(0, 8), spreadRadius: -6),
                    const BoxShadow(color: Color(0x80000000), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -4),
                  ],
                ),
                child: Icon(Ic.mAddRounded, size: 26, color: onAccent(a)),
              );
            }),
          ),
        ),
      );
}

Widget glassPanel(Wallpaper wp, Widget child) {
  if (!wp.active) return ColoredBox(color: kPanel, child: child);
  final a = (.62 + wp.panelDim * .4).clamp(.78, .95);
  final veil = ColoredBox(color: C.bg.withValues(alpha: wp.system ? a - .12 : a), child: child);
  if (!wp.hasImage) return veil;
  return BackdropFilter(filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28), child: veil);
}

Widget cardFill(Wallpaper wp, Widget child) {
  if (!wp.active) return child;
  if (!wp.hasImage) return glassPanel(wp, child);
  return Stack(fit: StackFit.expand, children: [
    const ColoredBox(color: C.bg),
    RepaintBoundary(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: max(wp.blur, 14), sigmaY: max(wp.blur, 14), tileMode: TileMode.mirror),
        child: const Backdrop(contentFrame: true),
      ),
    ),
    IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: (wp.panelDim * .9 + .08).clamp(.2, .92)))),
    child,
  ]);
}

class FrameSlot extends StatelessWidget {
  const FrameSlot({super.key, required this.padding, required this.r, required this.child});
  final EdgeInsets padding;
  final double r;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _FrameHolePainter(padding, r),
        child: Padding(padding: padding, child: child),
      );
}

class _FrameHolePainter extends CustomPainter {
  _FrameHolePainter(this.padding, this.r);
  final EdgeInsets padding;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final hole = padding.deflateRect(full);
    if (hole.width <= 0 || hole.height <= 0) {
      canvas.drawRect(full, Paint()..color = kBackdrop);
      return;
    }
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(full)
      ..addPath(SmoothRectangleBorder(borderRadius: sq(r)).getOuterPath(hole.deflate(.5)), Offset.zero);
    canvas.drawPath(path, Paint()..color = kBackdrop);
  }

  @override
  bool shouldRepaint(_FrameHolePainter o) => o.padding != padding || o.r != r;
}
