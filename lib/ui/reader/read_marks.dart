import 'dart:ui';

import '../../data/app_state.dart' show newId;
import '../../data/vault.dart';
import '../../logic/epub.dart';
import 'marker.dart';

export 'marker.dart' show markInks;

class ReadMark {
  ReadMark({String? id, this.flag = false, this.block = 0, this.char = 0, this.endBlock = 0, this.endChar = 0, this.page = 0, this.boxes = const [], this.text = '', this.ink = 0, this.note = '', this.chapter = '', DateTime? at})
      : id = id ?? newId(),
        at = at ?? DateTime.now();
  final String id;
  final bool flag;
  int block, char, endBlock, endChar;
  final int page;
  final List<List<double>> boxes;
  final String text;
  int ink;
  String note;
  final String chapter;
  final DateTime at;

  Color get color => markInks[ink.clamp(0, markInks.length - 1)];

  int from(EpubBook b) => b.offsetOf(block, char);
  int to(EpubBook b) => b.offsetOf(endBlock, endChar);

  Map<String, dynamic> toJson() => {
        'id': id,
        if (flag) 'flag': true,
        if (page > 0) 'page': page else 'a': [block, char],
        if (!flag && page == 0) 'z': [endBlock, endChar],
        if (boxes.isNotEmpty) 'boxes': boxes,
        if (text.isNotEmpty) 'text': text,
        if (ink != 0) 'ink': ink,
        if (note.isNotEmpty) 'note': note,
        if (chapter.isNotEmpty) 'chapter': chapter,
        'at': at.toIso8601String(),
      };

  static ReadMark? read(Map m) {
    try {
      List<int> pair(String k) => [for (final x in m[k] as List? ?? const [0, 0]) (x as num).toInt()];
      final a = pair('a'), z = pair('z');
      return ReadMark(
        id: m['id'] as String?,
        flag: m['flag'] == true,
        block: a[0],
        char: a[1],
        endBlock: z[0],
        endChar: z[1],
        page: (m['page'] as num?)?.toInt() ?? 0,
        boxes: [for (final b in m['boxes'] as List? ?? const []) [for (final x in b as List) (x as num).toDouble()]],
        text: m['text'] as String? ?? '',
        ink: (m['ink'] as num?)?.toInt() ?? 0,
        note: m['note'] as String? ?? '',
        chapter: m['chapter'] as String? ?? '',
        at: DateTime.tryParse(m['at'] as String? ?? ''),
      );
    } catch (_) {
      return null;
    }
  }

  void settle(EpubBook b) {
    if (flag || page > 0 || text.length < 4) return;
    final head = text.split('\n').first;
    final probe = head.substring(0, head.length.clamp(0, 60));
    bool here(int i, int at) => i < b.blocks.length && b.blocks[i].text.substring(at.clamp(0, b.blocks[i].text.length)).trimLeft().startsWith(probe);
    if (here(block, char)) return;
    if (block < b.blocks.length && b.blocks[block].text.substring(char.clamp(0, b.blocks[block].text.length)).trim().isEmpty && here(block + 1, 0)) return;
    final was = from(b), long = text.replaceAll('\n\n', '').length;
    int? best;
    for (var i = 0; i < b.blocks.length; i++) {
      final t = b.blocks[i].text;
      for (var at = t.indexOf(probe); at >= 0; at = t.indexOf(probe, at + 1)) {
        final o = b.offsetOf(i, at);
        if (best == null || (o - was).abs() < (best - was).abs()) best = o;
      }
    }
    if (best == null) return;
    final (sb, sc) = b.placeAt(best);
    final (eb, ec) = b.placeAt(best + long - 1);
    block = sb;
    char = sc;
    endBlock = eb;
    endChar = ec + 1;
  }
}

List<ReadMark> marksOf(Book b) => [for (final m in b.marks) if (ReadMark.read(m) case final ReadMark x when _fits(b, x)) x];

bool _fits(Book b, ReadMark m) => m.page > 0 == b.bySheet;

void keepMarks(Book b, List<ReadMark> l) {
  b.marks = [
    for (final m in b.marks) if (ReadMark.read(m) case final x when x == null || !_fits(b, x)) m,
    for (final m in l) m.toJson(),
  ];
  Vault.instance.keepReading(b);
}

bool placeFits(String place, {required bool pdf}) => place.isEmpty || place.contains(':') != pdf;

String sheetPlace(int page, [double down = 0]) => down < .01 ? '$page' : '$page@${down.toStringAsFixed(3)}';

(int, double) readSheet(String s) {
  final p = s.split(':').first.split('@');
  return (int.tryParse(p.first) ?? 0, p.length > 1 ? (double.tryParse(p[1]) ?? 0).clamp(0, 1).toDouble() : 0);
}

bool alreadyQuoted(String body, String cite) => '\n$body\n'.contains('\n$cite\n');

(int, int)? readPlace(String s) {
  final p = s.split(':');
  final a = int.tryParse(p.first), z = p.length > 1 ? int.tryParse(p[1]) : 0;
  return a == null || z == null || a < 0 || z < 0 ? null : (a, z);
}
