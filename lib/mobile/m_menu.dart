import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/dock.dart';
import '../app/icons.dart';
import '../app/nav.dart';
import '../app/sidebar.dart' show PanelCounts;
import '../app/theme.dart';
import '../data/app_state.dart';
import '../ui/common.dart' show toast;
import '../ui/glyph.dart';
import '../ui/kit.dart' show FitText;
import '../ui/lists/list_dialogs.dart';
import '../ui/search/command_palette.dart';
import 'm_kit.dart';

class _Spot {
  const _Spot(this.label, this.icon, this.color, this.dest, {this.sel});
  final String label;
  final IconData icon;
  final Color color;
  final Dest dest;
  final Sel? sel;
}

const _spots = [
  _Spot('Hoy', Ic.sun, mIcon, Dest.today),
  _Spot('Bandeja', Ic.inbox, mIcon, Dest.tasks, sel: Sel.smart(SmartList.inbox)),
  _Spot('Próximos', Ic.calendarRange, mIcon, Dest.upcoming),
  _Spot('Calendario', Ic.calendarDays, mIcon, Dest.calendar),
  _Spot('Hábitos', Ic.flame, mIcon, Dest.habits),
  _Spot('Notas', Ic.notebook, mIcon, Dest.notes),
  _Spot('Enfoque', Ic.timer, mIcon, Dest.focus),
  _Spot('Todas', Ic.squareCheck, mIcon, Dest.tasks, sel: Sel.smart(SmartList.all)),
  _Spot('Cuentas', Ic.hourglass, mIcon, Dest.countdowns),
];

const _more = [Dest.matrix, Dest.countdowns, Dest.stats, Dest.study, Dest.files, Dest.canvas, Dest.board, Dest.ai];

class MobileMenu extends StatelessWidget {
  const MobileMenu({super.key, required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final nav = context.watch<Nav>();
    final cn = PanelCounts(s);
    final lists = s.activeLists;

    void go(VoidCallback f) {
      onClose();
      f();
    }

    final on = [for (final x in _spots) if (destOn(x.dest)) x];
    final tiles = on.take(on.length >= 9 ? 9 : (on.length >= 6 ? 6 : 3)).toList();
    final shown = {for (final t in tiles) if (t.sel == null) t.dest};
    final rest = [for (final d in _more) if (destOn(d) && !shown.contains(d)) d];

    int? count(_Spot x) => switch (x.dest) {
          Dest.today => s.countFor(const Sel.smart(SmartList.today)),
          Dest.habits => cn.habitsDue,
          Dest.tasks when x.sel?.smart == SmartList.inbox => cn.inbox,
          Dest.tasks when x.sel?.smart == SmartList.all => s.countFor(const Sel.smart(SmartList.all)),
          _ => null,
        };
    bool isOn(_Spot x) => nav.dest == x.dest && (x.sel == null || nav.sel == x.sel);

    return Material(
      color: M.bg,
      child: SafeArea(
        right: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(M.side, Sp.md, M.side, Sp.md),
            child: Row(children: [
              Expanded(
                child: MPress(
                  radius: 22,
                  scale: .98,
                  onTap: () => go(() => showCommandPalette(context)),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(22)),
                    child: const Row(children: [
                      Icon(Ic.search, size: 19, color: C.faint),
                      SizedBox(width: 10),
                      Expanded(child: Text('Buscar', maxLines: 1, style: TextStyle(fontSize: 15.5, color: C.faint, fontWeight: FontWeight.w500))),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: Sp.sm),
              MRound(SolarIconsOutline.settings, tip: 'Ajustes', size: 44, onTap: () => go(() => nav.go(Dest.settings))),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(M.side, 0, M.side, Sp.x2), children: [
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.12,
                children: [
                  for (final x in tiles)
                    _Tile(
                      spot: x,
                      on: isOn(x),
                      count: count(x),
                      onTap: () => go(() => x.sel != null ? nav.select(x.sel!) : nav.go(x.dest)),
                      onLongPress: x.sel != null || dockTabs(s).contains(x.dest)
                          ? null
                          : () {
                              pinToDock(x.dest);
                              toast(context, '${destShort(x.dest)} está en la barra');
                            },
                    ),
                ],
              ),
              _Head('Listas', onAdd: () => newListDialog(context)),
              for (final l in lists)
                _Line(
                  lead: l.emoji.isEmpty
                      ? Container(width: 10, height: 10, decoration: BoxDecoration(color: l.colorValue, borderRadius: BorderRadius.circular(3.5)))
                      : Glyph(l.emoji, size: 20, color: l.colorValue),
                  label: l.name,
                  count: cn.lists[l.id] ?? 0,
                  on: nav.dest == Dest.tasks && nav.sel == Sel.list(l.id),
                  onTap: () => go(() => nav.select(Sel.list(l.id))),
                  onLongPress: () => editListDialog(context, l),
                ),
              if (lists.isEmpty) _Line(lead: const Icon(Ic.plus, size: 20, color: C.faint), label: 'Nueva lista', dim: true, onTap: () => newListDialog(context)),
              if (rest.isNotEmpty) ...[
                const _Head('Más'),
                for (final d in rest)
                  _Line(
                    lead: Icon(destLine(d), size: 20, color: destColor(d)),
                    label: destShort(d),
                    on: nav.dest == d,
                    onTap: () => go(() => nav.go(d)),
                    onLongPress: dockTabs(s).contains(d)
                        ? null
                        : () {
                            pinToDock(d);
                            toast(context, '${destShort(d)} está en la barra');
                          },
                  ),
              ],
              const Padding(
                padding: EdgeInsets.fromLTRB(Sp.xs, Sp.xl, Sp.xs, 0),
                child: Text('Mantén pulsada una sección para ponerla en la barra de abajo.', style: TextStyle(fontSize: 12.5, color: C.dim, height: 1.4)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.spot, required this.on, required this.count, required this.onTap, this.onLongPress});
  final _Spot spot;
  final bool on;
  final int? count;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        onLongPress: onLongPress,
        radius: 18,
        scale: .95,
        child: AnimatedContainer(
          duration: MMo.base,
          curve: MMo.ease,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          decoration: BoxDecoration(
            color: on ? M.card2 : M.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? Colors.white.withValues(alpha: .10) : Colors.transparent),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(spot.icon, size: 22, color: spot.color),
              const Spacer(),
              if (count != null && count! > 0)
                Text('$count', textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const Spacer(),
            FitText(spot.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? C.text : C.text2), minScale: .8),
          ]),
        ),
      );
}

class _Head extends StatelessWidget {
  const _Head(this.text, {this.onAdd});
  final String text;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.xl, 0, Sp.xs),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: C.faint))),
          if (onAdd != null) MRound(Ic.plus, tip: 'Nueva lista', size: 32, fill: Colors.transparent, color: C.faint, onTap: onAdd),
        ]),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.lead, required this.label, this.count = 0, this.on = false, this.dim = false, required this.onTap, this.onLongPress});
  final Widget lead;
  final String label;
  final int count;
  final bool on;
  final bool dim;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => MPress(
        onTap: onTap,
        onLongPress: onLongPress,
        radius: 14,
        scale: .98,
        child: AnimatedContainer(
          duration: MMo.base,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: on ? M.card : Colors.transparent, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            SizedBox(width: 24, child: Center(child: lead)),
            const SizedBox(width: 14),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: dim ? C.faint : (on ? C.text : C.text2)))),
            if (count > 0) Text('$count', style: const TextStyle(fontSize: 13.5, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
          ]),
        ),
      );
}
