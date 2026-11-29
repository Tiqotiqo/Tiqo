import 'dart:async';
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
import '../ui/kit.dart';
import 'native/drag_zone.dart';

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

    return SizedBox(
      height: kTopH,
      child: Row(
        children: [
          const SizedBox(width: 4),
          if (nav.hasSidebar) _Bare(Ic.panelLeft, 'Panel lateral', nav.toggleSidebar),
          _Bare(Ic.chevronLeft, 'Atrás', nav.canBack ? nav.back : null),
          _Bare(
            Ic.chevronRight,
            'Adelante',
            nav.canForward ? nav.forward : null,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = (c.maxWidth - 36) / nav.tabs.length;
                      final tw = w.clamp(90.0, 210.0);
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < nav.tabs.length; i++)
                            _Tab(
                              key: ObjectKey(nav.tabs[i]),
                              width: tw,
                              icon: info(nav.tabs[i]).$1,
                              label: info(nav.tabs[i]).$2,
                              on: i == nav.tab,
                              canClose: nav.tabs.length > 1,
                              onTap: () => nav.switchTab(i),
                              onClose: () => nav.closeTab(i),
                            ),
                          _Bare(
                            Ic.plus,
                            'Nueva pestaña (Ctrl T)',
                            () => nav.newTab(),
                          ),
                        ],
                      ),
                      );
                    },
                  ),
                ),
                const Expanded(child: DragZone()),
              ],
            ),
          ),
          _Bare(
            s.setting('topPinned', true) ? IcF.pin : Ic.pin,
            s.setting('topPinned', true) ? 'Ocultar barra (sale al acercar el ratón)' : 'Fijar barra',
            () => s.setSetting('topPinned', !s.setting('topPinned', true)),
            on: s.setting('topPinned', true),
          ),
          if (nav.dest != Dest.ai && destOn(Dest.ai)) _Bare(
            nav.right == 'ai' ? IcF.sparkle : Ic.sparkle,
            'Asistente',
            () => nav.setRight('ai'),
            on: nav.right == 'ai',
          ),
          _Bare(
            Ic.panelRight,
            'Panel derecho',
            () {
              if (nav.openTask != null) {
                nav.open(null);
                if (nav.right != null) nav.setRight(nav.right);
                return;
              }
              nav.setRight(nav.right ?? 'inbox');
            },
            on: nav.right != null || nav.openTask != null,
          ),
          const SizedBox(width: 4),
          if (isWindowsDesktop) ...[
            _Win(Ic.minus, NativeWindow.minimize),
            _Win(Ic.square, NativeWindow.toggleMaximize, small: true),
            _Win(Ic.x, NativeWindow.close, danger: true),
          ] else
            const SizedBox(width: 8),
        ],
      ),
    );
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
  bool _h = false;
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 32,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: (_h && en) || widget.on
                  ? Colors.white.withValues(alpha: widget.on ? .1 : .07)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: !en
                  ? Colors.white24
                  : (_h || widget.on ? Colors.white : Colors.white60),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tab extends StatefulWidget {
  const _Tab({
    super.key,
    required this.width,
    required this.icon,
    required this.label,
    required this.on,
    required this.canClose,
    required this.onTap,
    required this.onClose,
  });
  final double width;
  final IconData icon;
  final String label;
  final bool on;
  final bool canClose;
  final VoidCallback onTap;
  final VoidCallback onClose;
  @override
  State<_Tab> createState() => _TabState();
}

class _TabState extends State<_Tab> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTertiaryTapUp: widget.canClose ? (_) => widget.onClose() : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: widget.width,
          height: 32,
          margin: const EdgeInsets.only(right: 2),
          padding: const EdgeInsets.only(left: 12, right: 4),
          decoration: BoxDecoration(
            color: on
                ? const Color(0xFF222222)
                : (_h
                      ? Colors.white.withValues(alpha: .05)
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(9),
            border: on
                ? Border.all(color: Colors.white.withValues(alpha: .07))
                : null,
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 14,
                color: on ? Tq.of(context).accent : Colors.white54,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w500 : FontWeight.w500,
                    color: on ? Colors.white : Colors.white60,
                  ),
                ),
              ),
              if (widget.canClose)
                AnimatedOpacity(
                  opacity: on || _h ? 1 : 0,
                  duration: const Duration(milliseconds: 120),
                  child: _Bare(Ic.x, 'Cerrar', widget.onClose),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: SizedBox(
          width: 40,
          height: kTopH,
          child: Center(
            child: Icon(
              widget.icon,
              size: widget.small ? 12 : 14,
              color: _h ? Colors.white : Colors.white54,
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
        color: flat && !context.select<Wallpaper, bool>((w) => w.active) ? C.s3 : kBackdrop,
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
