import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:solar_icons/solar_icons.dart';
import '../app/tokens.dart';

Color get _ink => C.text;
Color get _inkSoft => C.text2;
Color get _ink2 => C.muted;
Color get _ink3 => C.faint;
Color get _hover => C.hover;
Color get _active => C.active;
Color get _lineStrong => C.line;
const _ease = Cubic(.23, 1, .32, 1);

class TreeItem {
  TreeItem({
    required this.key,
    required this.label,
    this.icon,
    this.lead,
    this.iconColor,
    this.count,
    this.on = false,
    this.onTap,
    this.onDouble,
    this.onMenu,
    this.onDrop,
    this.hint,
    List<TreeItem>? children,
    this.folder = false,
  }) : children = children ?? [];

  final String key;
  final String label;
  final IconData? icon;
  final Widget? lead;
  final Color? iconColor;
  final int? count;
  final bool on;
  final VoidCallback? onTap;
  final VoidCallback? onDouble;
  final VoidCallback? onMenu;
  final void Function(String id)? onDrop;
  final String? hint;
  final List<TreeItem> children;

  final bool folder;
}

List<Widget> buildTree(List<TreeItem> roots, {required Set<String> closed, required void Function(String key) toggle}) {
  final out = <Widget>[];
  void walk(List<TreeItem> items, List<bool> chain) {
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final last = i == items.length - 1;
      final open = it.folder && !closed.contains(it.key);
      out.add(TreeRow(
        key: ValueKey('tree:${it.key}'),
        item: it,
        depth: chain.length,
        chain: chain,
        last: last,
        open: open,
        onToggle: it.folder ? () => toggle(it.key) : null,
      ));
      if (open && it.children.isNotEmpty) walk(it.children, [...chain, !last]);
    }
  }

  walk(roots, const []);
  return out;
}

class TreeRow extends StatefulWidget {
  const TreeRow({super.key, required this.item, required this.depth, required this.chain, required this.last, this.open = false, this.onToggle});

  final TreeItem item;
  final int depth;

  final List<bool> chain;
  final bool last;
  final bool open;
  final VoidCallback? onToggle;

  static const double rowH = 30;
  static const double padL = 8;
  static const double iconW = 18;
  static const double indent = 20;

  static double iconCenter(int depth) => padL + depth * indent + iconW / 2;

  @override
  State<TreeRow> createState() => _TreeRowState();
}

class _TreeRowState extends State<TreeRow> {
  bool _h = false;
  bool _drag = false;

  @override
  Widget build(BuildContext context) {
    final it = widget.item;
    final on = it.on;
    final icon = it.icon ??
        (it.folder ? (widget.open && it.children.isNotEmpty ? SolarIconsBold.folderOpen : SolarIconsBold.folder) : SolarIconsOutline.fileText);
    final iconColor = it.iconColor ?? (it.folder ? _ink2 : (on ? _ink : _ink3));
    final Widget row = MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) {
        if (mounted) setState(() => _h = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          widget.onToggle?.call();
          it.onTap?.call();
        },
        onDoubleTap: it.onDouble,
        onSecondaryTap: it.onMenu,
        onLongPress: it.onMenu,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).width < 600 ? 40 : TreeRow.rowH,
          child: CustomPaint(
            painter: _Guides(depth: widget.depth, chain: widget.chain, last: widget.last),
            child: Padding(
              padding: EdgeInsets.only(left: widget.depth * TreeRow.indent),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                curve: _ease,
                margin: const EdgeInsets.symmetric(vertical: 1),
                padding: const EdgeInsets.only(left: TreeRow.padL, right: 6),
                decoration: BoxDecoration(
                  color: _drag ? _active : (on ? _active : (_h ? _hover : Colors.transparent)),
                  borderRadius: BorderRadius.circular(R.sm),
                  border: Border.all(color: _drag ? _lineStrong : Colors.transparent),
                ),
                child: Row(children: [
                  SizedBox(width: TreeRow.iconW, child: Center(child: it.lead ?? Icon(icon, size: 15.5, color: iconColor))),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      it.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Fs.sm,
                        fontWeight: on ? FontWeight.w500 : FontWeight.w500,
                        letterSpacing: -.1,
                        color: on || _h ? _ink : (widget.depth > 0 && !it.folder ? _ink2 : _inkSoft),
                      ),
                    ),
                  ),
                  if (it.hint != null) Text(it.hint!, style: TextStyle(fontSize: Fs.xxs, color: _ink3, fontFeatures: [FontFeature.tabularFigures()])),
                  if (it.count != null && it.count! > 0) CountBadge(it.count!, on: on),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
    if (it.onDrop != null) {
      final inner = row;
      return DragTarget<String>(
        onWillAcceptWithDetails: (_) {
          if (mounted && !_drag) setState(() => _drag = true);
          return true;
        },
        onLeave: (_) {
          if (mounted) setState(() => _drag = false);
        },
        onAcceptWithDetails: (d) {
          if (mounted) setState(() => _drag = false);
          it.onDrop!(d.data);
        },
        builder: (_, __, ___) => inner,
      );
    }
    return row;
  }
}

class CountBadge extends StatelessWidget {
  const CountBadge(this.n, {super.key, this.on = false});
  final int n;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 20),
        height: 18,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: on ? C.s7 : C.fill, borderRadius: BorderRadius.circular(R.xs)),
        child: Text('$n', style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: on ? _ink : _ink3, height: 1, fontFeatures: const [FontFeature.tabularFigures()])),
      );
}

class _Guides extends CustomPainter {
  _Guides({required this.depth, required this.chain, required this.last});
  final int depth;
  final List<bool> chain;
  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    if (depth == 0) return;
    final p = Paint()
      ..color = C.guide
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final mid = size.height / 2;
    for (var k = 0; k < depth - 1; k++) {
      if (chain[k + 1]) {
        final x = TreeRow.iconCenter(k).roundToDouble() + .5;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
      }
    }
    final x = TreeRow.iconCenter(depth - 1).roundToDouble() + .5;
    final endX = depth * TreeRow.indent + TreeRow.padL - 3;
    const r = 5.0;
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x, mid - r)
      ..quadraticBezierTo(x, mid, x + r, mid)
      ..lineTo(endX, mid);
    canvas.drawPath(path, p);
    if (!last) canvas.drawLine(Offset(x, mid - r), Offset(x, size.height), p);
  }

  @override
  bool shouldRepaint(_Guides o) => o.depth != depth || o.last != last || !listEquals(o.chain, chain);
}
