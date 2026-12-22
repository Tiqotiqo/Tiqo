import 'dart:ui';

import '../../app/tokens.dart';
import '../../data/app_state.dart' show newId;
import '../../data/vault.dart';
import '../../logic/epub.dart';

const markInks = [C.amber, C.green, C.blue, C.rose];

/// Un subrayado o un marcador, de un EPUB (bloque y letra) o de un PDF (página y cajas).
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

  /// Si el archivo ha cambiado, el subrayado vuelve a su frase.
  void settle(EpubBook b) {
    if (flag || page > 0 || text.length < 4) return;
    final head = text.split('\n').first;
    final probe = head.substring(0, head.length.clamp(0, 60));
    if (block < b.blocks.length && b.blocks[block].text.startsWith(probe, char.clamp(0, b.blocks[block].text.length))) return;
    for (var i = 0; i < b.blocks.length; i++) {
      final at = b.blocks[i].text.indexOf(probe);
      if (at < 0) continue;
      final (eb, ec) = b.placeAt(b.offsetOf(i, at) + (to(b) - from(b)).clamp(1, text.length + 1));
      block = i;
      char = at;
      endBlock = eb;
      endChar = ec;
      return;
    }
  }
}

List<ReadMark> marksOf(Book b) => [for (final m in b.marks) ?ReadMark.read(m)];

void keepMarks(Book b, List<ReadMark> l) {
  b.marks = [for (final m in l) m.toJson()];
  Vault.instance.saveBook(b);
}

(int, int)? readPlace(String s) {
  final p = s.split(':');
  final a = int.tryParse(p.first), z = p.length > 1 ? int.tryParse(p[1]) : 0;
  return a == null || z == null || a < 0 || z < 0 ? null : (a, z);
}
