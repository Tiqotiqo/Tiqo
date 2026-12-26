import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/flashcards.dart' show plainGaps;
import '../../logic/emojis.dart' show stickersToEmoji;
import '../../logic/note_blocks.dart';
import '../../logic/note_columns.dart';
import '../../logic/note_gaps.dart' show MarkSyntax;
import '../../logic/note_inks.dart' show stripInk;
import '../dots.dart' show pigment;
import '../kit.dart';
import 'note_md.dart' show CheckMark;

enum FaceKind { text, head, todo, done, bullet, quote, code, piece, link }

class FaceLine {
  const FaceLine(this.kind, this.text, {this.icon});
  final FaceKind kind;
  final String text;
  final IconData? icon;
}

final _tag = RegExp(r'(?<![\w#/&])#[\p{L}\d_/-]+', unicode: true);

final _mark = RegExp(MarkSyntax.source);

String plainLine(String l) => plainGaps(stickersToEmoji(stripInk(l)))
    .replaceAll(RegExp(r'\]\]\s+\[\['), ']], [[')
    .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '')
    .replaceAllMapped(RegExp(r'!?\[\[([^\]|]+)(?:\|([^\]]*))?\]\]'), (m) => m[2] ?? m[1]!)
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!)
    .replaceAll(_tag, '')
    .replaceAllMapped(_mark, (m) => m[1]!)
    .replaceAllMapped(RegExp(r'(\*\*|__|~~|`|\*|\$)(.+?)\1'), (m) => m[2]!)
    .replaceAllMapped(RegExp(r':([a-zA-Z][a-zA-Z0-9]{1,40}):'), (_) => '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

final _onlyLinks = RegExp(r'^(?:!?\[\[[^\]]+\]\]|[\s,·.;:]|(?<![\w#/&])#[\p{L}\d_/-]+)+$', unicode: true);

const _folderHues = [0xFF4F90EC, 0xFFA693F2, 0xFFEC7096, 0xFFEFA03E, 0xFF4DBD72, 0xFF45BFB4, 0xFFF0C64C, 0xFFF2675A];

Color folderColor(String folder) {
  if (folder.isEmpty) return C.slate;
  final roots = {for (final f in Vault.instance.folders) f.split('/').first}.toList();
  final i = roots.indexOf(folder.split('/').first);
  return pigment(Color(_folderHues[(i < 0 ? 0 : i) % _folderHues.length]));
}

String noteGist(Note n) {
  final l = faceLines(n.id, n.body);
  final links = [for (final x in l) if (x.kind == FaceKind.link) x.text];
  if (links.length == l.length && links.isNotEmpty) return links.join(', ');
  return [for (final x in l) if (x.kind != FaceKind.head && x.kind != FaceKind.code && x.kind != FaceKind.link) x.text].take(3).join(' · ');
}

final _cache = <String, (int, List<FaceLine>)>{};

List<FaceLine> faceLines(String id, String body) {
  final hit = _cache[id];
  if (hit != null && hit.$1 == body.hashCode) return hit.$2;
  final v = Vault.instance;
  final out = <FaceLine>[];
  void add(FaceKind k, String t, {IconData? icon}) {
    if (t.isNotEmpty) out.add(FaceLine(k, t, icon: icon));
  }

  for (final b in splitBlocks(body.length > 4000 ? body.substring(0, 4000) : body)) {
    if (out.length >= 9) break;
    final src = b.source.trim();
    switch (b.kind) {
      case BlockKind.front || BlockKind.rule:
        break;
      case BlockKind.heading:
        add(FaceKind.head, plainLine(src.replaceFirst(RegExp(r'^#+\s*'), '')));
      case BlockKind.item:
        for (final l in src.split(RegExp(r'\r?\n'))) {
          final m = RegExp(r'^\s*(?:[-*+]|\d+[.)])\s+(?:\[([ xX])\]\s+)?(.*)$').firstMatch(l);
          if (m != null) add(m[1] == null ? FaceKind.bullet : (m[1] == ' ' ? FaceKind.todo : FaceKind.done), plainLine(m[2]!));
        }
      case BlockKind.quote:
        if (NoteColumns.parse(src) case final c?) {
          add(FaceKind.quote, plainLine([if (c.title.isNotEmpty) c.title, for (final x in c.cols) x.text.replaceAll(RegExp(r'^```.*$', multiLine: true), '')].join(' · ')));
          break;
        }
        add(FaceKind.quote, plainLine(src.replaceAll(RegExp(r'^\s*> ?(\[!\w+\][+-]?)?', multiLine: true), '')));
      case BlockKind.table:
        add(FaceKind.piece, src.split('\n').first.split('|').map(plainLine).where((x) => x.isNotEmpty).join(' · '), icon: Ic.table);
      case BlockKind.math:
        add(FaceKind.piece, tr('Formula', 'Fórmula'), icon: Ic.sigma);
      case BlockKind.embed:
        add(FaceKind.piece, plainLine(src), icon: Ic.notebook);
      case BlockKind.fence || BlockKind.indented:
        final ls = src.split(RegExp(r'\r?\n'));
        final lang = ls.first.replaceAll(RegExp(r'^[`~]+'), '').trim().toLowerCase();
        final ref = ls.length > 1 ? ls[1].trim() : '';
        switch (lang) {
          case 'board' || 'tablero' || 'sketch' || 'canvas' || 'lienzo':
            final name = v.boards[ref]?.title ?? v.sketches[ref]?.title;
            if (name != null) add(FaceKind.piece, name, icon: v.boards.containsKey(ref) ? Ic.board : Ic.sketch);
          case 'db' || 'database':
            add(FaceKind.piece, v.dbs[ref]?.name ?? '', icon: Ic.database);
          case 'book':
            add(FaceKind.piece, v.books[ref]?.title ?? '', icon: Ic.book2);
          case 'books':
            add(FaceKind.piece, tr('Bookshelf', 'Estantería'), icon: Ic.book);
          case 'audio':
            add(FaceKind.piece, tr('Voice note', 'Nota de voz'), icon: IcF.play);
          case 'mermaid':
            add(FaceKind.piece, tr('Diagram', 'Diagrama'), icon: Ic.gitBranch);
          default:
            for (final l in ls.skip(b.kind == BlockKind.fence ? 1 : 0).where((l) => l.trim().isNotEmpty && !l.startsWith('```')).take(3)) {
              out.add(FaceLine(FaceKind.code, l.trimRight()));
            }
        }
      case BlockKind.para:
        if (src.contains('[[') && _onlyLinks.hasMatch(src)) {
          for (final m in Note.linkRe.allMatches(src)) {
            add(FaceKind.link, (m[2] == null || m[2]!.length < 2 ? m[1]! : m[2]!.substring(1)).trim());
          }
        } else if (src.contains('::') && src.split('\n').every((l) => l.contains('::'))) {
          for (final l in src.split('\n')) {
            add(FaceKind.bullet, plainLine(l.split('::').first));
          }
        } else {
          add(FaceKind.text, plainLine(src));
        }
    }
  }
  if (_cache.length > 2000) _cache.clear();
  _cache[id] = (body.hashCode, out);
  return out;
}

class NoteFace extends StatelessWidget {
  const NoteFace({super.key, required this.id, required this.body, this.max = 7});
  final String id;
  final String body;
  final int max;

  @override
  Widget build(BuildContext context) {
    final lines = faceLines(id, body);
    if (lines.isEmpty) return const _Blank();
    final out = <Widget>[];
    var left = max;
    FaceKind? last;
    final v = Vault.instance;
    final links = lines.where((l) => l.kind == FaceKind.link).length;
    var shownLinks = 0;
    for (final l in lines) {
      if (left <= 0) break;
      if (l.kind == FaceKind.link && links > 4 && shownLinks == 3) {
        out.add(_LinkRow('+${links - 3}', last: true));
        shownLinks++;
        left--;
        continue;
      }
      if (l.kind == FaceKind.link && shownLinks > 3) continue;
      final text = l.kind == FaceKind.text || l.kind == FaceKind.quote;
      final take = text ? (left > 4 ? 4 : left) : 1;
      left -= text ? (l.text.length / 42).ceil().clamp(1, take) : 1;
      if (l.kind == FaceKind.link) {
        shownLinks++;
        final to = v.byTitle(l.text);
        out.add(Padding(padding: EdgeInsets.only(top: last == null || last == FaceKind.link ? 0 : 6), child: _LinkRow(l.text, color: to == null ? null : folderColor(to.folder), known: to != null, last: shownLinks == links)));
        last = l.kind;
        continue;
      }
      final color = switch (l.kind) { FaceKind.head => C.text2, FaceKind.done || FaceKind.quote => C.faint, _ => C.muted };
      final st = TextStyle(
        fontSize: l.kind == FaceKind.code ? Fs.xs : Fs.sm,
        height: 1.4,
        color: color,
        fontFamily: l.kind == FaceKind.code ? 'GeistMono' : null,
        fontWeight: l.kind == FaceKind.head ? FontWeight.w600 : FontWeight.w500,
        decoration: l.kind == FaceKind.done ? TextDecoration.lineThrough : null,
        decorationColor: C.dim,
      );
      final t = Text(l.text, maxLines: take, overflow: TextOverflow.ellipsis, softWrap: text, style: st);
      final Widget? lead = switch (l.kind) {
        FaceKind.todo || FaceKind.done => CheckMark(l.kind == FaceKind.done, size: 12),
        FaceKind.bullet => SizedBox(width: 12, child: Center(child: SizedBox(width: 4, height: 4, child: DecoratedBox(decoration: BoxDecoration(color: C.dim, shape: BoxShape.circle))))),
        FaceKind.piece => Icon(l.icon, size: 13, color: C.faint),
        _ => null,
      };
      out.add(Padding(
        padding: EdgeInsets.only(top: last == null ? 0 : (l.kind == last ? 2 : 6)),
        child: lead == null ? t : Row(children: [SizedBox(width: 13, child: lead), const SizedBox(width: 8), Expanded(child: t)]),
      ));
      last = l.kind;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: out);
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow(this.text, {this.color, this.known = false, required this.last});
  final String text;
  final Color? color;
  final bool known;
  final bool last;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _Branch(color ?? C.dim, known, last, more: color == null && !known && text.startsWith('+')),
        child: Padding(
          padding: const EdgeInsets.only(left: 26, top: 2, bottom: 2),
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: known ? C.text2 : C.faint)),
        ),
      );
}

class _Branch extends CustomPainter {
  _Branch(this.color, this.known, this.last, {this.more = false});
  final Color color;
  final bool known, last, more;

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = C.lineStrong;
    canvas.drawPath(
        Path()
          ..moveTo(3, 0)
          ..lineTo(3, y - 5)
          ..quadraticBezierTo(3, y, 8, y)
          ..lineTo(12, y),
        line);
    if (!last) canvas.drawLine(Offset(3, y - 5), Offset(3, s.height), line);
    if (more) return;
    const at = 17.0;
    if (known) {
      canvas.drawCircle(Offset(at, y), 3, Paint()..color = color);
    } else {
      canvas.drawCircle(Offset(at, y), 2.6, line..color = C.dim);
    }
  }

  @override
  bool shouldRepaint(_Branch o) => o.color != color || o.known != known || o.last != last || o.more != more;
}

class _Blank extends StatelessWidget {
  const _Blank();

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        for (final w in const [.92, .74, .4])
          FractionallySizedBox(
            widthFactor: w,
            child: Container(height: 5, margin: const EdgeInsets.only(top: 7, bottom: 3), decoration: BoxDecoration(color: C.lineStrong.withValues(alpha: .07), borderRadius: BorderRadius.circular(R.pill))),
          ),
      ]);
}
