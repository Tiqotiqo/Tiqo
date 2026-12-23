import 'package:flutter/material.dart';

import '../../app/lang.dart';
import '../../logic/note_blocks.dart';
import '../common.dart';
import '../kit.dart';
import 'note_face.dart' show plainLine;

typedef Heading = ({int level, String text, int start});

final _under = RegExp(r'^.*\S.*\n {0,3}(-+|=+)$');

List<Heading> noteHeadings(String body) {
  final out = <Heading>[];
  for (final b in splitBlocks(body)) {
    final under = b.kind == BlockKind.para && _under.hasMatch(b.source.trimRight());
    if (b.kind != BlockKind.heading && !under) continue;
    final m = under ? null : RegExp(r'^ {0,3}(#{1,6})\s*(.*?)\s*#*\s*$', multiLine: true).firstMatch(b.source);
    final level = m != null ? m[1]!.length : (b.source.trimRight().endsWith('=') ? 1 : 2);
    final text = plainLine(m != null ? m[2]! : b.source.split('\n').first);
    if (text.isNotEmpty) out.add((level: level, text: text, start: b.start));
  }
  return out;
}

class NoteOutline extends StatefulWidget {
  const NoteOutline({super.key, required this.body, required this.at, required this.onGo});
  final ValueNotifier<TextEditingValue> body;

  final ValueNotifier<int> at;
  final void Function(Heading h) onGo;

  @override
  State<NoteOutline> createState() => _NoteOutlineState();
}

class _NoteOutlineState extends State<NoteOutline> {
  String? _text;
  List<Heading> _heads = const [];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([widget.body, widget.at]),
        builder: (context, _) {
          final text = widget.body.value.text;
          if (text != _text) {
            _text = text;
            _heads = noteHeadings(text);
          }
          if (_heads.length < 2) return const SizedBox.shrink();
          final top = _heads.map((h) => h.level).reduce((a, b) => a < b ? a : b);
          final now = _heads.lastIndexWhere((h) => h.start <= widget.at.value).clamp(0, _heads.length - 1);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('On this page', 'En esta nota'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
            const SizedBox(height: Sp.xs + 2),
            for (final (i, h) in _heads.indexed) _row(h, (h.level - top).clamp(0, 3), i == now),
            const SizedBox(height: Sp.lg + 2),
          ]);
        },
      );

  Widget _row(Heading h, int depth, bool on) => Transform.translate(
        offset: const Offset(-10, 0),
        child: Semantics(
          selected: on,
          button: true,
          child: Hover(
            onTap: () => widget.onGo(h),
            r: R.sm,
            scale: .99,
            padding: EdgeInsets.fromLTRB(10 + depth * 12, 6, 10, 6),
            builder: (hot) => Row(children: [
              SizedBox.square(
                dimension: 8,
                child: Center(
                  child: AnimatedContainer(
                    duration: Mo.slow,
                    curve: Mo.settle,
                    width: on ? 8 : (depth == 0 ? 6 : 4),
                    height: on ? 8 : (depth == 0 ? 6 : 4),
                    decoration: BoxDecoration(shape: BoxShape.circle, color: on ? C.text : (hot ? C.dim : C.ghost)),
                  ),
                ),
              ),
              const SizedBox(width: Sp.sm + 2),
              Expanded(child: Text(h.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, height: 1.3, color: on || hot ? C.text : (depth == 0 ? C.text2 : C.muted)))),
            ]),
          ),
        ),
      );
}
