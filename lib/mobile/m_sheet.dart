import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:solar_icons/solar_icons.dart';

import '../app/theme.dart';
import '../ui/common.dart' show EdgeFade;
import '../ui/motion/motion.dart' show KeyboardPad;
import 'm_kit.dart';
import 'm_sheet_route.dart';
import '../app/lang.dart';

bool mSheets(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

Future<T?> showMSheet<T>(BuildContext context, {required WidgetBuilder builder, bool scroll = true, bool grouped = false}) {
  HapticFeedback.selectionClick();
  return pushMSheet<T>(context, (ctx) => _Sheet(scroll: scroll, grouped: grouped, child: Builder(builder: builder)));
}

Future<T?> pushMSheet<T>(BuildContext context, WidgetBuilder builder, {Rect? from}) {
  final nav = Navigator.of(context);
  return nav.push<T>(MSheetRoute<T>(
    from: from,
    themes: InheritedTheme.capture(from: context, to: nav.context),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(ctx).top),
      child: MSheetDrag(
        child: BottomSheet(
          enableDrag: false,
          onClosing: () {},
          backgroundColor: Colors.transparent,
          elevation: 0,
          shape: const RoundedRectangleBorder(),
          constraints: const BoxConstraints(maxWidth: 640),
          builder: builder,
        ),
      ),
    ),
  ));
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.child, required this.scroll, this.grouped = false});
  final Widget child;
  final bool scroll;

  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final kb = mq.viewInsets.bottom;
    final max = (mq.size.height - kb) * .9;
    return KeyboardPad(
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: EdgeInsets.fromLTRB(8, 0, 8, mq.padding.bottom > 0 ? 6 : 0),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: max),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(color: grouped ? M.sheet : M.card, borderRadius: BorderRadius.circular(28)),
                clipBehavior: Clip.antiAlias,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const _Grabber(),
                  Flexible(child: scroll ? EdgeFade(top: 0, bottom: 48, child: SingleChildScrollView(child: child)) : child),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: Center(
          child: Container(width: 36, height: 4, decoration: BoxDecoration(color: M.grabber, borderRadius: BorderRadius.circular(2))),
        ),
      );
}

class MAction<T> {
  const MAction(this.value, this.label, {this.icon, this.mark, this.danger = false, this.group = 0, this.selected = false, this.sub, this.color});
  final T value;
  final String label;
  final String? sub;
  final IconData? icon;
  final Widget? mark;
  final Color? color;
  final bool danger;
  final bool selected;

  final int group;
}

Future<T?> showMActions<T>(BuildContext context, List<MAction<T>> opts, {String? title, String? sub}) => showMSheet<T>(
      context,
      grouped: true,
      builder: (ctx) {
        final groups = <int, List<MAction<T>>>{};
        for (final o in opts) {
          groups.putIfAbsent(o.group, () => []).add(o);
        }
        final keys = groups.keys.toList()..sort();
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.3)),
                  if (sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, color: C.faint)),
                    ),
                ]),
              ),
            for (var g = 0; g < keys.length; g++) ...[
              if (g > 0) const SizedBox(height: 8),
              _Block(children: [for (final o in groups[keys[g]]!) _ActionRow(o, () => Navigator.pop(ctx, o.value))]),
            ],
          ]),
        );
      },
    );

Future<T?> showMPick<T>(BuildContext context, String title, List<MAction<T>> opts) => showMActions<T>(context, opts, title: title);

class _Block extends StatelessWidget {
  const _Block({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Padding(padding: EdgeInsets.only(left: 16), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))));
      rows.add(children[i]);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(color: M.tile, child: Column(mainAxisSize: MainAxisSize.min, children: rows)),
    );
  }
}

class _ActionRow<T> extends StatelessWidget {
  const _ActionRow(this.o, this.onTap);
  final MAction<T> o;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = o.danger ? M.red : C.text;
    return MPress(
      onTap: onTap,
      scale: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            if (o.icon != null) ...[
              SizedBox(width: 22, child: o.mark == null ? Icon(o.icon, size: 20, color: o.danger ? M.red : (o.color == null ? C.text2 : C.ink(o.color!))) : Center(child: o.mark)),
              const SizedBox(width: 14),
            ] else
              const SizedBox(width: 4),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w600, color: fg)),
                if (o.sub != null) Text(o.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, color: C.faint)),
              ]),
            ),
            if (o.selected) MTick(size: 20, color: C.text),
          ]),
        ),
      ),
    );
  }
}

class MSheetHead extends StatelessWidget {
  const MSheetHead(this.title, {super.key, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
        child: Row(children: [
          Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4))),
          trailing ?? MRound(SolarIconsOutline.closeCircle, size: 40, fill: M.card2, tip: tr('Close', 'Cerrar'), onTap: () => Navigator.maybePop(context)),
        ]),
      );
}
