import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../app/lang.dart';
import '../../data/vault.dart';
import '../common.dart' show EdgeFade;
import '../kit.dart';
import 'note_md.dart';
import 'notes_view.dart' show NoteNav;

class LinkPeek extends StatefulWidget {
  const LinkPeek({super.key, required this.child});
  final Widget child;

  static bool asking = false;
  static String? answer;

  static String? hrefOf(TapGestureRecognizer r) {
    asking = true;
    answer = null;
    try {
      r.onTap?.call();
    } finally {
      asking = false;
    }
    return answer;
  }

  static const width = 340.0, height = 260.0;
  static const wait = Duration(milliseconds: 320), leave = Duration(milliseconds: 200);

  @override
  State<LinkPeek> createState() => _LinkPeekState();
}

class _LinkPeekState extends State<LinkPeek> {
  Timer? _show, _hide;
  OverlayEntry? _entry;
  String? _href;
  bool _inside = false;

  String? _linkAt(Offset global) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    final hit = BoxHitTestResult();
    box.hitTest(hit, position: box.globalToLocal(global));
    for (final e in hit.path) {
      final t = e.target;
      if (t is! TextSpan || t.recognizer is! TapGestureRecognizer) continue;
      return LinkPeek.hrefOf(t.recognizer! as TapGestureRecognizer);
    }
    return null;
  }

  void _move(PointerHoverEvent e) {
    if (e.kind != PointerDeviceKind.mouse) return;
    final href = _linkAt(e.position);
    final to = href != null && href.startsWith('tiqo:') ? href : null;
    if (to == _href) return;
    _href = to;
    _show?.cancel();
    if (to == null) return _away();
    final note = Vault.instance.byTitle(Uri.decodeComponent(to.substring(5)));
    if (note == null) return _away();
    _show = Timer(LinkPeek.wait, () => _open(note, e.position));
  }

  void _away() {
    _hide?.cancel();
    if (_entry == null) return;
    _hide = Timer(LinkPeek.leave, () {
      if (!_inside) _close();
    });
  }

  void _close() {
    _show?.cancel();
    _hide?.cancel();
    _href = null;
    _inside = false;
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
    NoteNav.instance.removeListener(_close);
  }

  void _open(Note n, Offset at) {
    if (!mounted) return;
    final href = _href;
    _close();
    _href = href;
    NoteNav.instance.addListener(_close);
    final over = Overlay.of(context, rootOverlay: true);
    final area = over.context.findRenderObject()! as RenderBox;
    final p = area.globalToLocal(at), room = area.size;
    final up = p.dy + 18 + LinkPeek.height > room.height && p.dy > room.height / 2;
    final left = (p.dx - 40).clamp(8.0, (room.width - LinkPeek.width - 8).clamp(8.0, double.infinity));
    _entry = OverlayEntry(
      builder: (_) => Positioned(
        left: left.roundToDouble(),
        top: up ? null : (p.dy + 18).roundToDouble(),
        bottom: up ? (room.height - p.dy + 14).roundToDouble() : null,
        width: LinkPeek.width,
        child: MouseRegion(
          onEnter: (_) => _inside = true,
          onExit: (_) {
            _inside = false;
            _away();
          },
          child: _Face(note: n, up: up, onOpen: () {
            _close();
            NoteNav.instance.openNote(n.id);
          }),
        ),
      ),
    );
    over.insert(_entry!);
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerSignal: (_) => _close(),
        onPointerDown: (_) => _close(),
        child: MouseRegion(
          opaque: false,
          onHover: _move,
          onExit: (_) {
            _show?.cancel();
            _href = null;
            _away();
          },
          child: widget.child,
        ),
      );
}

class _Face extends StatelessWidget {
  const _Face({required this.note, required this.up, required this.onOpen});
  final Note note;
  final bool up;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final body = note.body.trim();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
      duration: Mo.slow,
      curve: Mo.enter,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.scale(scale: .97 + .03 * t, alignment: up ? Alignment.bottomLeft : Alignment.topLeft, child: child),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpen,
            child: Container(
              constraints: const BoxConstraints(maxHeight: LinkPeek.height),
              decoration: sqBox(color: C.s5, r: R.md, shadow: Sh.float),
              padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, 0),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(note.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.2, height: 1.25)),
                if (note.folder.isNotEmpty) Text(note.folder, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
                const SizedBox(height: Sp.sm),
                Flexible(
                  child: body.isEmpty
                      ? Padding(padding: const EdgeInsets.only(bottom: Sp.lg), child: Text(tr('Empty note', 'Nota vacía'), style: TextStyle(fontSize: Fs.sm, color: C.dim)))
                      : EdgeFade(
                          top: 0,
                          bottom: 40,
                          child: SingleChildScrollView(
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: Sp.lg),
                            child: IgnorePointer(child: NoteMd(body.length > 900 ? '${body.substring(0, 900)}…' : body, folder: note.folder, depth: 2)),
                          ),
                        ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
