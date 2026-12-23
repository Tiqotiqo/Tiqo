import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import 'wallpaper.dart';
import 'icons.dart';
import 'native/win_native.dart';
import 'nav.dart';
import 'shell.dart' show DragArea;
import 'sidebar.dart' show destIcons, smartIcons;
import 'theme.dart';
import '../ui/common.dart' show EdgeFade;
import '../ui/kit.dart';
import '../ui/postits/postits.dart';
import '../ui/mascot.dart';
import 'native/drag_zone.dart';
import 'lang.dart';
import 'split_view.dart' show pickSplit, splitMenu;

const kTopH = 42.0;

class TopBar2 extends StatelessWidget {
  const TopBar2({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final s = context.read<AppState>();
    context.select<AppState, String>((s) => '${s.setting('topPinned', true)}|${nav.tabs.map((t) => t.dest == Dest.tasks ? s.titleOf(t.sel) : '').join('|')}');
    (IconData, String) info(NavTab t) {
      if (t.dest == Dest.tasks) {
        return (
          t.sel.smart != null
              ? (smartIcons[t.sel.smart] ?? Ic.list)
              : (t.sel.tag != null ? Ic.hash : Ic.list),
          s.titleOf(t.sel),
        );
      }
      return destIcons[t.dest] ?? (Ic.file, '');
    }

    final chrome = context.select<AppState, bool>((s) => s.setting('frame', 'cards') == 'flat' && s.setting('layout', 'studio') == 'studio') && !context.watch<Wallpaper>().active;
    final fill = Tq.of(context).bg;
    return DragArea(child: SizedBox(
      height: kTopH,
      child: Row(
        children: [
          const SizedBox(width: 4),
          if (!context.select<AppState, bool>((s) => s.setting('layout', 'studio') == 'studio')) ...[const SizedBox(width: 6), const MascotBadge(size: 34), const SizedBox(width: 2)],
          if (nav.hasSidebar) _Bare(Ic.panelLeft, tr('Side panel  Ctrl \\', 'Panel lateral  Ctrl \\'), nav.toggleSidebar),
          _Bare(Ic.chevronLeft, tr('Back  Alt ←', 'Atrás  Alt ←'), nav.canBack ? nav.back : null),
          _Bare(
            Ic.chevronRight,
            tr('Forward  Alt →', 'Adelante  Alt →'),
            nav.canForward ? nav.forward : null,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _TabStrip(info: info, chrome: chrome, fill: fill),
          ),
          if (nav.wide)
            Builder(
              builder: (bc) => _Bare(
                Ic.split,
                nav.split == null ? tr('Split view  Ctrl Alt D', 'Vista dividida  Ctrl Alt D') : tr('Split view options', 'Opciones de la vista dividida'),
                () => nav.split == null ? pickSplit(bc, at: rectOf(bc)?.bottomLeft) : splitMenu(bc, at: rectOf(bc)?.bottomLeft),
                on: nav.split != null,
              ),
            ),
          if (nav.wide) ValueListenableBuilder<bool>(valueListenable: PostItTray.open, builder: (c, on, _) => _Bare(on ? IcF.stickyNote : Ic.stickyNote, tr('Sticky notes', 'Post-its'), () => PostItTray.show(c), on: on)),
          _Bare(
            s.setting('topPinned', true) ? IcF.pin : Ic.pin,
            s.setting('topPinned', true) ? tr('Hide bar (shows when the mouse gets close)', 'Ocultar barra (sale al acercar el ratón)') : tr('Pin bar', 'Fijar barra'),
            () => s.setSetting('topPinned', !s.setting('topPinned', true)),
          ),
          if (nav.dest != Dest.ai && destOn(Dest.ai)) _Bare(
            nav.right == 'ai' ? IcF.sparkle : Ic.sparkle,
            'Tiqo  Ctrl J',
            () => nav.setRight('ai'),
            on: nav.right == 'ai',
          ),
          _Bare(
            Ic.panelRight,
            tr('Right panel  Ctrl .', 'Panel derecho  Ctrl .'),
            () {
              if (nav.openTask != null) {
                nav.open(null);
                if (nav.right != null) nav.closeRight();
                return;
              }
              nav.setRight(nav.right ?? 'inbox');
            },
            on: nav.rightShown || nav.openTask != null,
          ),
          const SizedBox(width: 4),
          if (hasNativeWindow) ...[
            _Win(Ic.minus, NativeWindow.minimize),
            _Win(Ic.square, NativeWindow.toggleMaximize, small: true),
            _Win(Ic.x, NativeWindow.close, danger: true),
          ] else
            const SizedBox(width: 8),
        ],
      ),
    ));
  }
}

class _Bare extends StatefulWidget {
  const _Bare(this.icon, this.tip, this.onTap, {this.on = false});
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  final bool on;
  @override
  State<_Bare> createState() => _BareState();
}

class _BareState extends State<_Bare> {
  bool _h = false, _down = false;
  @override
  Widget build(BuildContext context) {
    final en = widget.onTap != null;
    return Tooltip(
      message: widget.tip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: en ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 30,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: (_h && en) || widget.on ? C.veil(_down ? .14 : (widget.on ? .1 : .07)) : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: !en ? C.ghost : (_h || widget.on ? C.text : C.muted),
            ),
          ),
        ),
      ),
    );
  }
}

class _Slot {
  _Slot(this.tab);
  final NavTab tab;
  bool leaving = false;
  double left = 0, width = 0;
}

class _TabStrip extends StatefulWidget {
  const _TabStrip({required this.info, required this.chrome, required this.fill});
  final (IconData, String) Function(NavTab) info;
  final bool chrome;
  final Color fill;

  @override
  State<_TabStrip> createState() => _TabStripState();
}

class _TabStripState extends State<_TabStrip> {
  final _slots = <_Slot>[];
  final _scroll = ScrollController();
  NavTab? _drag;
  double _dx = 0;
  NavTab? _seen;

  static const _min = 38.0, _max = 200.0, _active = 128.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _sync(List<NavTab> tabs) {
    for (final x in _slots) {
      x.leaving = !tabs.contains(x.tab);
    }
    if (reduceMotion) _slots.removeWhere((x) => x.leaving);
    final gone = [for (final (i, x) in _slots.indexed) if (x.leaving) (i, x)];
    final kept = {for (final x in _slots) if (!x.leaving) x.tab: x};
    _slots
      ..clear()
      ..addAll([for (final t in tabs) kept[t] ?? _Slot(t)]);
    for (final (i, x) in gone) {
      _slots.insert(min(i, _slots.length), x);
    }
  }

  void _follow(NavTab cur, double view) {
    if (_seen == cur) return;
    _seen = cur;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _scroll.position.maxScrollExtent <= 0) return;
      final x = _slots.where((e) => e.tab == cur).firstOrNull;
      if (x == null) return;
      final to = (x.left + x.width / 2 - view / 2).clamp(0.0, _scroll.position.maxScrollExtent);
      reduceMotion ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: Mo.slow, curve: Mo.enter);
    });
  }

  void _dragged(double d) {
    final nav = Nav.instance;
    final i = nav.tabs.indexOf(_drag!);
    if (i < 0) return;
    setState(() => _dx += d);
    double w(int k) => _slots.firstWhere((x) => x.tab == nav.tabs[k]).width;
    if (_dx > 0 && i < nav.tabs.length - 1 && _dx > w(i + 1) / 2) {
      _dx -= w(i + 1);
      nav.moveTab(i, i + 1);
    } else if (_dx < 0 && i > 0 && -_dx > w(i - 1) / 2) {
      _dx += w(i - 1);
      nav.moveTab(i, i - 1);
    }
  }

  Future<void> _menu(NavTab t, Offset at) async {
    final nav = Nav.instance;
    final i = nav.tabs.indexOf(t);
    if (i < 0) return;
    final many = nav.tabs.length > 1;
    final r = await menuAt<String>(context, at, [
      MenuOpt('dup', tr('Duplicate', 'Duplicar'), icon: Ic.copy),
      if (t.dest != nav.dest && !Nav.noSplit.contains(t.dest)) MenuOpt('side', tr('Open on the side', 'Abrir al lado'), icon: Ic.split),
      if (nav.wide && t.dest == nav.dest && nav.split == null && !Nav.noSplit.contains(t.dest)) MenuOpt('split', tr('Split with…', 'Dividir con…'), icon: Ic.split),
      if (nav.canReopenTab) MenuOpt('back', tr('Reopen the closed tab', 'Reabrir la cerrada'), icon: Ic.rotateCcw, keys: tr('Ctrl Shift T', 'Ctrl Mayús T')),
      if (many) MenuOpt('close', tr('Close', 'Cerrar'), icon: Ic.x, divider: true, keys: i == nav.tab ? 'Ctrl W' : null),
      if (nav.tabs.length > 2) MenuOpt('others', tr('Close the others', 'Cerrar las demás')),
      if (nav.tabs.length > 2 && i > 0 && i < nav.tabs.length - 1) MenuOpt('right', tr('Close to the right', 'Cerrar las de la derecha')),
    ]);
    final now = nav.tabs.indexOf(t);
    if (now < 0) return;
    switch (r) {
      case 'dup':
        nav.duplicateTab(now);
      case 'side':
        nav.openSplit(t.dest);
      case 'split':
        if (mounted) await pickSplit(context, at: at);
      case 'back':
        nav.reopenTab();
      case 'close':
        nav.closeTab(now);
      case 'others':
        nav.closeTabsWhere(now);
      case 'right':
        nav.closeTabsWhere(now, rightOnly: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<Nav>();
    final tabs = nav.tabs;
    _sync(tabs);
    final cur = tabs[nav.tab];
    return LayoutBuilder(builder: (context, c) {
      final room = max(_active, c.maxWidth - 38 - 40);
      final n = tabs.length;
      final even = room / n;
      final w = even >= _active ? min(even, _max) : max(_min, (room - _active) / max(1, n - 1));
      final aw = max(w, _active);
      var x = 0.0;
      for (final e in _slots) {
        e.left = x;
        e.width = e.leaving ? 0 : (e.tab == cur ? aw : w);
        x += e.width;
      }
      final total = x;
      final view = min(total, room);
      _follow(cur, view);
      final ordered = [for (final e in _slots) if (e.tab != _drag) e, for (final e in _slots) if (e.tab == _drag) e];
      final strip = SizedBox(
        width: total,
        height: kTopH,
        child: Stack(clipBehavior: Clip.none, children: [
          for (final e in ordered)
            _Moving(
              key: ObjectKey(e.tab),
              left: e.left + (e.tab == _drag ? _dx : 0),
              width: e.width,
              still: e.tab == _drag,
              onGone: e.leaving ? () => setState(() => _slots.remove(e)) : null,
              child: _Tab(
                icon: widget.info(e.tab).$1,
                label: widget.info(e.tab).$2,
                on: e.tab == cur && !e.leaving,
                tight: e.width < 64,
                lifted: e.tab == _drag,
                canClose: n > 1,
                chrome: widget.chrome,
                fill: widget.fill,
                onTap: () => nav.switchTab(tabs.indexOf(e.tab)),
                onClose: () => nav.closeTab(tabs.indexOf(e.tab)),
                onMenu: (at) => _menu(e.tab, at),
                onDragStart: n < 2 ? null : () => setState(() {
                  _drag = e.tab;
                  _dx = 0;
                }),
                onDrag: _dragged,
                onDragEnd: () => setState(() => _drag = null),
              ),
            ),
        ]),
      );
      return Row(children: [
        SizedBox(
          width: view,
          height: kTopH,
          child: total <= room + .5
              ? strip
              : Listener(
                  onPointerSignal: (e) {
                    if (e is! PointerScrollEvent || !_scroll.hasClients) return;
                    final d = e.scrollDelta.dy.abs() > e.scrollDelta.dx.abs() ? e.scrollDelta.dy : e.scrollDelta.dx;
                    _scroll.jumpTo((_scroll.offset + d).clamp(0.0, _scroll.position.maxScrollExtent));
                  },
                  child: EdgeFade(
                    horizontal: true,
                    top: 36,
                    bottom: 36,
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                      child: SingleChildScrollView(controller: _scroll, scrollDirection: Axis.horizontal, child: strip),
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 4),
        _Bare(Ic.plus, tr('New tab  Ctrl T', 'Nueva pestaña  Ctrl T'), nav.newTab),
        const Expanded(child: DragZone()),
      ]);
    });
  }
}

class _Moving extends StatelessWidget {
  const _Moving({super.key, required this.left, required this.width, required this.still, required this.child, this.onGone});
  final double left;
  final double width;
  final bool still;
  final VoidCallback? onGone;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Offset>(
        tween: Tween(begin: Offset(left, reduceMotion ? width : 0), end: Offset(left, width)),
        duration: still || reduceMotion ? Duration.zero : (onGone == null ? Mo.slow : Mo.fast),
        curve: Mo.enter,
        onEnd: onGone,
        child: child,
        builder: (_, v, child) => Positioned(
          left: v.dx,
          width: v.dy,
          top: 0,
          bottom: 0,
          child: Opacity(opacity: (v.dy / _TabStripState._min).clamp(0.0, 1.0), child: child),
        ),
      );
}

class _Tab extends StatefulWidget {
  const _Tab({
    required this.icon,
    required this.label,
    required this.on,
    required this.tight,
    required this.lifted,
    required this.canClose,
    required this.onTap,
    required this.onClose,
    required this.onMenu,
    required this.onDragStart,
    required this.onDrag,
    required this.onDragEnd,
    this.chrome = false,
    this.fill = Colors.transparent,
  });
  final bool chrome;
  final Color fill;
  final IconData icon;
  final String label;
  final bool on;
  final bool tight;
  final bool lifted;
  final bool canClose;
  final VoidCallback onTap;
  final VoidCallback onClose;
  final ValueChanged<Offset> onMenu;
  final VoidCallback? onDragStart;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;
  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.on, chrome = widget.chrome, drag = widget.onDragStart != null;
    final body = LayoutBuilder(builder: (context, c) {
      final small = c.maxWidth < 56;
      return AnimatedContainer(
        duration: Mo.fast,
        height: chrome ? 36 : 30,
        padding: EdgeInsets.only(left: small ? 0 : 11, right: small ? 0 : 5),
        decoration: BoxDecoration(
          color: widget.lifted && !chrome ? C.picked : (on ? (chrome ? widget.fill : (C.light ? C.s4 : C.s6)) : (_h ? C.hover : Colors.transparent)),
          borderRadius: chrome ? const BorderRadius.vertical(top: Radius.circular(10)) : BorderRadius.circular(R.pill),
          boxShadow: on && !chrome ? Sh.thumb : null,
        ),
        child: small
            ? (c.maxWidth < 16 ? null : Center(child: Icon(widget.icon, size: 15, color: on ? C.text : (_h ? C.text2 : C.faint))))
            : Row(children: [
                Icon(widget.icon, size: 14, color: on ? C.text : C.faint),
                const SizedBox(width: Sp.sm),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: on ? C.text : (_h ? C.text2 : C.muted)),
                  ),
                ),
                if (widget.canClose && c.maxWidth > 84)
                  AnimatedOpacity(
                    opacity: on || _h ? 1 : 0,
                    duration: Mo.fast,
                    child: Hover(
                      onTap: widget.onClose,
                      r: R.pill,
                      hoverColor: C.lineStrong,
                      builder: (h) => SizedBox.square(dimension: 20, child: Icon(Ic.x, size: 12, color: h ? C.text : C.faint)),
                    ),
                  ),
              ]),
      );
    });
    return Tooltip(
      message: widget.tight ? widget.label : '',
      child: MouseRegion(
        onEnter: (_) => setState(() => _h = true),
        onExit: (_) => setState(() => _h = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTertiaryTapUp: widget.canClose ? (_) => widget.onClose() : null,
          onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
          onHorizontalDragStart: drag ? (_) => widget.onDragStart!() : null,
          onHorizontalDragUpdate: drag ? (d) => widget.onDrag(d.delta.dx) : null,
          onHorizontalDragEnd: drag ? (_) => widget.onDragEnd() : null,
          onHorizontalDragCancel: drag ? widget.onDragEnd : null,
          child: Align(
            alignment: chrome ? Alignment.bottomCenter : Alignment.center,
            child: CustomPaint(
              painter: chrome && on ? _TabFeet(widget.fill) : null,
              child: Padding(padding: EdgeInsets.symmetric(horizontal: chrome ? 8 : 1), child: body),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabFeet extends CustomPainter {
  _TabFeet(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const r = 8.0;
    final p = Paint()..color = color;
    final b = size.height;
    final left = Path()
      ..moveTo(0, b)
      ..arcToPoint(Offset(r, b - r), radius: const Radius.circular(r), clockwise: false)
      ..lineTo(r, b)
      ..close();
    final right = Path()
      ..moveTo(size.width, b)
      ..arcToPoint(Offset(size.width - r, b - r), radius: const Radius.circular(r))
      ..lineTo(size.width - r, b)
      ..close();
    canvas.drawPath(left, p);
    canvas.drawPath(right, p);
  }

  @override
  bool shouldRepaint(_TabFeet o) => o.color != color;
}

class _Win extends StatefulWidget {
  const _Win(this.icon, this.onTap, {this.danger = false, this.small = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  final bool small;
  @override
  State<_Win> createState() => _WinState();
}

class _WinState extends State<_Win> {
  bool _h = false, _down = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        child: SizedBox(
          width: 38,
          height: kTopH,
          child: Center(
            child: AnimatedContainer(
              duration: _h ? Mo.fast : Mo.slow,
              curve: Mo.ease,
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: !_h ? C.red.withValues(alpha: 0) : (widget.danger ? C.red.withValues(alpha: _down ? .8 : 1) : C.veil(_down ? .16 : .09)),
              ),
              child: Icon(widget.icon, size: widget.small ? 12 : 14, color: _h ? (widget.danger ? Colors.white : C.text) : C.muted),
            ),
          ),
        ),
      ),
    );
  }
}

class AutoTopBar extends StatefulWidget {
  const AutoTopBar({super.key});
  @override
  State<AutoTopBar> createState() => _AutoTopBarState();
}

class _AutoTopBarState extends State<AutoTopBar> {
  bool _shown = false;
  Timer? _hide;

  void _set(bool v) {
    _hide?.cancel();
    if (v) {
      if (!_shown) setState(() => _shown = true);
      return;
    }
    _hide = Timer(const Duration(milliseconds: 380), () {
      if (mounted && _shown) setState(() => _shown = false);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pinned = context.select<AppState, bool>((s) => s.setting('topPinned', true) == true);
    final flat = context.select<AppState, bool>((s) => s.setting('frame', 'cards') == 'flat');
    final shown = _shown || pinned;
    return MouseRegion(
      opaque: false,
      onEnter: (_) => _set(true),
      onExit: (_) => _set(false),
      child: AnimatedContainer(
        duration: shown ? Mo.page : Mo.panel,
        curve: Mo.settle,
        height: shown ? kTopH : Sp.sm,
        color: flat && !context.select<Wallpaper, (bool, bool)>((w) => (w.active, w.picture && w.hasImage)).$1 ? C.s3 : kBackdrop,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            minHeight: kTopH,
            maxHeight: kTopH,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: shown ? const TopBar2(key: ValueKey('bar')) : const DragArea(key: ValueKey('drag'), child: SizedBox.expand()),
            ),
          ),
        ),
      ),
    );
  }
}
