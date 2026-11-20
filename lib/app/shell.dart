import 'dart:math';
import 'dart:ui';

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/gestures.dart' show kPrimaryMouseButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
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
import '../ui/tasks/quick_add.dart';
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
import '../ui/lock.dart';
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

class Shell extends StatefulWidget {
  const Shell({super.key});

  static bool debugPalette = false;

  static bool debugMore = false;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  final _rootFocus = FocusNode(debugLabel: 'root');

  @override
  void initState() {
    super.initState();
    if (Shell.debugPalette) {
      Shell.debugPalette = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showCommandPalette(context);
      });
    }
  }

  bool get _editing {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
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
    if (ctrl && k == LogicalKeyboardKey.keyK) {
      showCommandPalette(context);
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyL && AppLock.instance.enabled) {
      AppLock.instance.lock();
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
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      final label = s.undoLabel;
      if (s.undo()) toast(context, 'Deshecho: $label');
      return KeyEventResult.handled;
    }
    if (!ctrl && k == LogicalKeyboardKey.keyN) {
      if (nav.dest != Dest.tasks && nav.dest != Dest.today) nav.go(Dest.today);
      if (nav.wide) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => nav.quickAddFocus.requestFocus(),
        );
      } else {
        showQuickAddSheet(
          context,
          nav.dest == Dest.today ? const Sel.smart(SmartList.today) : nav.sel,
        );
      }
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
    _rootFocus.dispose();
    super.dispose();
  }

  Widget _page(Dest d, VoidCallback? menu) => switch (d) {
    Dest.home => HomeView(onMenu: menu),
    Dest.today => TodayView(onMenu: menu),
    Dest.upcoming => UpcomingView(onMenu: menu),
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
  };

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    context.watch<AppState>();
    final tq = Tq.of(context);
    return Focus(
      focusNode: _rootFocus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 900;
          nav.wide = wide;
          final current = ValueKey(nav.dest);
          final content = AnimatedSwitcher(
            duration: Mo.page,
            reverseDuration: Mo.page,
            layoutBuilder: (cur, prev) => Stack(fit: StackFit.expand, children: [...prev, ?cur]),
            transitionBuilder: (child, a) {
              final incoming = child.key == current;
              if (!incoming) {
                return FadeTransition(opacity: CurvedAnimation(parent: a, curve: const Interval(.55, 1, curve: Curves.easeOut)), child: child);
              }
              final c = CurvedAnimation(parent: a, curve: const Interval(.25, 1, curve: Mo.ease));
              return FadeTransition(
                opacity: c,
                child: AnimatedBuilder(
                  animation: c,
                  child: child,
                  builder: (_, child) => Transform.translate(offset: Offset(0, (1 - c.value) * 8), child: child),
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
          if (wide &&
              context.watch<AppState>().setting('layout', 'studio') ==
                  'studio') {
            final detail = nav.openTask != null;
            final ai = nav.right == 'ai' && destOn(Dest.ai);
            final panelW = ai
                ? (c.maxWidth > 1500 ? 420.0 : 380.0)
                : (c.maxWidth > 1400 ? 360.0 : 330.0);
            final panelOn = (detail || nav.right != null) && c.maxWidth >= 1000;
            final listW = c.maxWidth > 1300 ? 260.0 : 240.0;
            final sideOn = nav.sidebar && nav.hasSidebar;
            final wp = context.watch<Wallpaper>();
            final glassy = wp.active;
            final flat = context.watch<AppState>().setting('frame', 'cards') == 'flat';
            final double gap = flat ? 0 : 8;
            final double cardR = flat ? 0 : context.watch<AppState>().setting('cornerRadius', 20.0).clamp(R.md, 26.0);
            final sideColor = flat ? C.s3 : kPanel;
            final Widget rightChild = detail
                ? TaskDetail(
                    key: ValueKey(nav.openTask),
                    id: nav.openTask!,
                    onClose: () => nav.open(null),
                  )
                : ai
                ? const AiView(key: ValueKey('ai'), compact: true)
                : const InboxPanel(key: ValueKey('inbox'));
            return Scaffold(
              key: _scaffold,
              backgroundColor: glassy ? Colors.transparent : (flat ? sideColor : kBackdrop),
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
                                curve: Curves.easeOutCubic,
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
                                    child: cardFill(wp, Material(type: MaterialType.transparency, child: content)),
                                  ),
                                ),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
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
            final panelOn = (detail || nav.sidePanel) && c.maxWidth >= 1100;
            final sideW = context.watch<AppState>().setting('sideWidth', 264.0);
            final right =
                context.watch<AppState>().setting('sideSide', 'left') ==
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
                                                : const InboxPanel(
                                                    key: ValueKey('inbox'),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(child: Paper(child: content)),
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
                                Expanded(child: Paper(child: content)),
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
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _BottomBar._showMore(context, nav);
            });
          }
          final fab = nav.dest == Dest.tasks || nav.dest == Dest.calendar || nav.dest == Dest.today || nav.dest == Dest.upcoming;
          return Scaffold(
            key: _scaffold,
            backgroundColor: tq.chrome,
            drawer: Drawer(
              width: min(300, c.maxWidth * .86),
              backgroundColor: tq.chrome,
              child: Sidebar(
                onPicked: () => _scaffold.currentState?.closeDrawer(),
              ),
            ),
            body: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, 0, 0),
                child: Paper(
                  radiusOverride: const BorderRadius.vertical(
                    top: Radius.circular(26),
                    bottom: Radius.circular(R.xl),
                  ),
                  child: content,
                ),
              ),
            ),
            floatingActionButton: fab
                ? FloatingActionButton(
                    tooltip: 'Nueva tarea',
                    onPressed: () => showQuickAddSheet(
                      context,
                      nav.dest == Dest.today
                          ? const Sel.smart(SmartList.today)
                          : nav.sel,
                    ),
                    backgroundColor: tq.ink,
                    foregroundColor: tq.bg,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(Ic.mAddRounded, size: 28),
                  )
                : null,
            bottomNavigationBar: const _BottomBar(),
          );
        },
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
          context.watch<AppState>().setting('cornerRadius', 20.0),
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
        if (wp.hasImage) const Backdrop(textured: true),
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
                Colors.black.withValues(alpha: wp.panelDim * .8),
                Colors.black.withValues(alpha: wp.panelDim),
                Colors.black.withValues(alpha: min(.95, wp.panelDim * 1.25)),
              ],
            ),
          ),
        ),
        Material(type: MaterialType.transparency, child: child),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: Colors.white.withValues(alpha: .11)),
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
    if (!isWindowsDesktop || !Wallpaper.instance.hideTitle) {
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
            curve: Curves.easeOutCubic,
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
                    ? const Color(0xFFFF5A4E)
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
  static DateTime _last = DateTime(0);

  @override
  Widget build(BuildContext context) {
    if (!isWindowsDesktop) return child;
    return Stack(children: [
      Positioned.fill(child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (e.buttons != kPrimaryMouseButton) return;
        final now = DateTime.now();
        if (now.difference(_last) < const Duration(milliseconds: 400)) {
          _last = DateTime(0);
          NativeWindow.toggleMaximize();
          return;
        }
        _last = now;
        NativeWindow.drag();
      },
      )),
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
          round(Ic.panelLeft, 'Barra lateral', nav.toggleSidebar),
          round(Ic.squarePen, 'Nueva tarea (N)', () {
            if (nav.dest != Dest.today && nav.dest != Dest.tasks) {
              nav.go(Dest.today);
            }
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => nav.quickAddFocus.requestFocus(),
            );
          }),
          round(Ic.chevronLeft, 'Atrás', nav.canBack ? nav.back : null),
          round(
            Ic.chevronRight,
            'Adelante',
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
                            'Buscar o crear lo que sea…',
                            style: TextStyle(
                              color: tq.chromeMuted,
                              fontSize: 14,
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
                              fontSize: 11,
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
            'Calendario',
            () => nav.go(Dest.calendar),
            on: nav.dest == Dest.calendar,
          ),
          round(
            Ic.panelRight,
            'Panel derecho',
            nav.togglePanel,
            on: nav.sidePanel,
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar();

  static const _more = [
    Dest.upcoming,
    Dest.tasks,
    Dest.notes,
    Dest.study,
    Dest.board,
    Dest.canvas,
    Dest.files,
    Dest.ai,
    Dest.focus,
    Dest.matrix,
    Dest.countdowns,
    Dest.stats,
    Dest.settings,
  ];

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final tq = Tq.of(context);
    context.watch<AppState>();
    final items = [
      for (final x in const [
        (Dest.home, Ic.house, 'Inicio'),
        (Dest.today, Ic.sun, 'Hoy'),
        (Dest.calendar, Ic.calendarDays, 'Calendario'),
        (Dest.habits, Ic.flame, 'Hábitos'),
      ])
        if (destOn(x.$1)) x,
    ];
    final more = !items.any((x) => x.$1 == nav.dest);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, Sp.sm),
        child: Glass(
          radius: BorderRadius.circular(tq.radius + 14),
          child: SizedBox(
            height: 62,
            child: Row(
              children: [
                for (final (d, icon, label) in items)
                  Expanded(
                    child: _BarItem(
                      icon: icon,
                      label: label,
                      on: nav.dest == d,
                      onTap: () => nav.go(d),
                    ),
                  ),
                Expanded(
                  child: _BarItem(
                    icon: more ? (destIcons[nav.dest]?.$1 ?? Ic.layoutGrid) : Ic.layoutGrid,
                    label: more ? (destIcons[nav.dest]?.$2 ?? 'Más') : 'Más',
                    on: more,
                    onTap: () => _showMore(context, nav),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _showMore(BuildContext context, Nav nav) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Sp.lg, 0, Sp.lg, Sp.lg),
          child: LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 520 ? 5 : 4;
              final w = (c.maxWidth - (cols - 1) * Sp.sm) / cols;
              return Wrap(
                spacing: Sp.sm,
                runSpacing: Sp.sm,
                children: [
                  for (final d in _more.where(destOn))
                    SizedBox(
                      width: w,
                      child: _MoreTile(
                        icon: destIcons[d]!.$1,
                        label: destIcons[d]!.$2,
                        on: nav.dest == d,
                        onTap: () {
                          Navigator.pop(ctx);
                          nav.go(d);
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.icon, required this.label, required this.on, required this.onTap});
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
    onTap: () {
      haptic();
      onTap();
    },
    r: R.md,
    on: on,
    builder: (h) => SizedBox(
      height: 76,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: on ? C.s6 : C.s3,
              borderRadius: BorderRadius.circular(R.md),
              border: Border.all(color: on ? C.lineStrong : C.line),
            ),
            child: Icon(icon, size: 20, color: on || h ? C.text : C.muted),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: appFont, fontSize: Fs.xs, fontWeight: FontWeight.w500, color: on ? C.text : C.muted),
          ),
        ],
      ),
    ),
  );
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tq = Tq.of(context);
    return Pressable(
      onTap: () {
        haptic();
        onTap();
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: springMs,
            curve: springBouncy,
            padding: EdgeInsets.symmetric(
              horizontal: on ? 18 : 10,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: on ? tq.accent.withValues(alpha: .18) : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Icon(icon, size: 21, color: on ? tq.accent : tq.muted),
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: springMs,
            style: TextStyle(
              fontFamily: appFont,
              fontSize: 11,
              fontWeight: on ? FontWeight.w500 : FontWeight.w500,
              color: on ? tq.text : tq.muted,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ],
      ),
    );
  }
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
    const Backdrop(contentFrame: true),
    IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: (.32 + wp.lum * .45).clamp(0, .8)))),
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
