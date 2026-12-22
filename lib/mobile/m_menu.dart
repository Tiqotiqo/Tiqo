import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/dock.dart';
import '../app/icons.dart';
import '../app/nav.dart';
import '../app/sidebar.dart' show PanelCounts;
import '../app/theme.dart';
import '../data/app_state.dart';
import '../ui/common.dart' show toast, EdgeFade;
import '../ui/glyph.dart';
import '../ui/kit.dart' show FitText;
import '../ui/lists/list_dialogs.dart';
import '../ui/search/command_palette.dart';
import 'm_kit.dart';
import 'm_sheet.dart';
import 'm_sheet_route.dart';
import '../app/lang.dart';

class _Spot {
  const _Spot(this.label, this.icon, this.color, this.dest, {this.sel});
  final String label;
  final IconData icon;
  final Color color;
  final Dest dest;
  final Sel? sel;
}

final _spots = [
  _Spot(tr('Today', 'Hoy'), Ic.sun, mIcon, Dest.today),
  _Spot(tr('Inbox', 'Bandeja'), Ic.inbox, mIcon, Dest.tasks, sel: Sel.smart(SmartList.inbox)),
  _Spot(tr('Upcoming', 'Próximos'), Ic.calendarRange, mIcon, Dest.upcoming),
  _Spot(tr('Calendar', 'Calendario'), Ic.calendarDays, mIcon, Dest.calendar),
  _Spot(tr('Habits', 'Hábitos'), Ic.flame, mIcon, Dest.habits),
  _Spot(tr('Notes', 'Notas'), Ic.notebook, mIcon, Dest.notes),
  _Spot('Focus', Ic.timer, mIcon, Dest.focus),
  _Spot(tr('All', 'Todas'), Ic.squareCheck, mIcon, Dest.tasks, sel: Sel.smart(SmartList.all)),
  _Spot(tr('Studies', 'Estudios'), Ic.student, mIcon, Dest.study),
  _Spot(tr('Countdowns', 'Cuentas'), Ic.hourglass, mIcon, Dest.countdowns),
];

const _more = [Dest.matrix, Dest.countdowns, Dest.stats, Dest.study, Dest.library, Dest.data, Dest.files, Dest.canvas, Dest.board, Dest.ai];

/// Abre el menú desde la barra de abajo. Devuelve la ruta para que un gesto pueda llevarla con el dedo.
MDockMenuRoute showMMenu(BuildContext context) {
  final nav = Navigator.of(context, rootNavigator: true);
  HapticFeedback.selectionClick();
  final r = MDockMenuRoute(
    themes: InheritedTheme.capture(from: context, to: nav.context),
    builder: (ctx) => MSheetDrag(
      span: MDockMenuRoute.panelOf(ctx).height * .8,
      child: MobileMenu(onClose: () => Navigator.of(ctx).pop()),
    ),
  );
  nav.push(r);
  return r;
}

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
      color: M.card,
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        removeBottom: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 6),
            child: Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: C.lineStrong, borderRadius: BorderRadius.circular(2)))),
          ),
          Expanded(
            child: EdgeFade(top: 18, bottom: 40, child: ListView(padding: const EdgeInsets.fromLTRB(_pad, 0, _pad, Sp.x2), children: [
              LayoutBuilder(builder: (context, c) {
                final w = (c.maxWidth - 16) / 3;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final x in tiles)
                    SizedBox(
                      width: w,
                      height: math.max(84, 52 + 32 * MediaQuery.textScalerOf(context).scale(1)),
                      child: _Tile(
                        spot: x,
                        on: isOn(x),
                        count: count(x),
                        onTap: () => go(() => x.sel != null ? nav.select(x.sel!) : nav.go(x.dest)),
                        onLongPress: x.sel != null || dockTabs(s).contains(x.dest) ? null : () => _pinSheet(context, x.dest),
                      ),
                    ),
                ]);
              }),
              _Head(tr('Lists', 'Listas'), onAdd: () => newListDialog(context)),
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
              if (lists.isEmpty) _Line(lead: const Icon(Ic.plus, size: 20, color: C.faint), label: tr('New list', 'Nueva lista'), dim: true, onTap: () => newListDialog(context)),
              if (rest.isNotEmpty) ...[
                _Head(tr('More', 'Más')),
                for (final d in rest)
                  _Line(
                    lead: Icon(destLine(d), size: 20, color: destColor(d)),
                    label: destShort(d),
                    on: nav.dest == d,
                    onTap: () => go(() => nav.go(d)),
                    onLongPress: dockTabs(s).contains(d) ? null : () => _pinSheet(context, d),
                  ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(12, Sp.xl, 12, Sp.sm),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(width: 24, child: Icon(SolarIconsOutline.pinList, size: 20, color: C.dim)),
                  const SizedBox(width: 14),
                  Expanded(child: Text(tr('Hold your finger on a section to put it in your bottom bar.', 'Deja el dedo sobre una sección para ponerla en tu barra de abajo.'), style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.35))),
                ]),
              ),
            ])),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(_pad, 4, _pad, _pad),
            child: Row(children: [
              Expanded(
                child: MPress(
                  radius: 24,
                  scale: .98,
                  onTap: () {
                    final root = Nav.instance.navigatorKey.currentContext ?? context;
                    go(() => showCommandPalette(root));
                  },
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(24)),
                    child: Row(children: [
                      const Icon(Ic.search, size: 20, color: C.faint),
                      const SizedBox(width: 10),
                      Expanded(child: Text(tr('Search', 'Buscar'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.base, color: C.faint, fontWeight: FontWeight.w500))),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: Sp.sm),
              MRound(SolarIconsOutline.settings, tip: tr('Settings', 'Ajustes'), size: 48, fill: M.card2, onTap: () => go(() => nav.go(Dest.settings))),
            ]),
          ),
        ]),
      ),
    );
  }
}

const _pad = 10.0;

Future<void> _pinSheet(BuildContext context, Dest d) async {
  final tabs = dockTabs(AppState.instance);
  final at = await showMSheet<int>(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(destLine(d), size: 22, color: destColor(d)),
          const SizedBox(width: 10),
          Expanded(child: Text(tr('Put ${destShort(d)} in the bar', 'Poner ${destShort(d)} en la barra'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3))),
        ]),
        Padding(
          padding: EdgeInsets.only(top: 4, bottom: 16),
          child: Text(tr('Tap the section you want to change.', 'Toca la sección que quieres cambiar.'), style: TextStyle(fontSize: Fs.md, color: C.faint)),
        ),
        Row(children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: MPress(
                onTap: () => Navigator.pop(ctx, i),
                haptic: true,
                radius: 18,
                scale: .94,
                child: Container(
                  height: 78,
                  decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(18)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(destLine(tabs[i]), size: 22, color: C.text2),
                    const SizedBox(height: 8),
                    FitText(destShort(tabs[i]), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.muted), minScale: .75),
                  ]),
                ),
              ),
            ),
          ],
        ]),
      ]),
    ),
  );
  if (at == null) return;
  pinToDock(d, at: at);
  if (context.mounted) toast(context, tr('${destShort(d)} is in the bar', '${destShort(d)} está en la barra'));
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
            color: on ? C.picked : M.card2,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(spot.icon, size: 22, color: spot.color),
              const Spacer(),
              if (count != null && count! > 0)
                Text('$count', textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const Spacer(),
            FitText(spot.label, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: on ? C.text : C.text2), minScale: .8),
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
        padding: const EdgeInsets.fromLTRB(12, Sp.lg, 4, Sp.xs),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w700, color: C.faint))),
          if (onAdd != null) MRound(Ic.plus, tip: tr('New list', 'Nueva lista'), size: 32, fill: Colors.transparent, color: C.faint, onTap: onAdd),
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
        radius: 18,
        scale: .98,
        child: AnimatedContainer(
          duration: MMo.base,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: on ? C.picked : Colors.transparent, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            SizedBox(width: 24, child: Center(child: lead)),
            const SizedBox(width: 14),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: dim ? C.faint : (on ? C.text : C.text2)))),
            if (count > 0) ...[const SizedBox(width: 12), Text('$count', style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontFeatures: [FontFeature.tabularFigures()]))],
          ]),
        ),
      );
}
