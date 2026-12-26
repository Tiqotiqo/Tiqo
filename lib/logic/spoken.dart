import '../app/lang.dart';
import 'note_blocks.dart';
import 'note_columns.dart';
import 'note_refs.dart';
import 'spoken_math.dart';

class SpokenPart {
  const SpokenPart(this.start, this.end, this.text);
  final int start, end;
  final String text;
}

String spokenLang(String text) {
  final w = RegExp(r'[\p{L}]+', unicode: true).allMatches(text.toLowerCase()).take(400).map((m) => m[0]!).toList();
  int hits(Set<String> s) => w.where(s.contains).length;
  final es = hits(const {'el', 'la', 'los', 'las', 'de', 'que', 'y', 'en', 'un', 'una', 'es', 'por', 'con', 'para', 'del', 'se', 'más', 'como'});
  final en = hits(const {'the', 'of', 'and', 'to', 'in', 'is', 'that', 'it', 'for', 'with', 'are', 'this', 'on', 'as', 'an', 'be', 'by'});
  return (es - en).abs() < 2 ? Lang.code : (es > en ? 'es' : 'en');
}

typedef SpokenName = String? Function(String kind, String id);

const _prose = {BlockKind.para, BlockKind.heading, BlockKind.item, BlockKind.quote};

List<SpokenPart> spokenParts(String text, {int from = 0, int? to, String? lang, SpokenName? nameOf}) {
  final blocks = splitBlocks(text);
  final es = (lang ?? spokenLang([for (final b in blocks) if (_prose.contains(b.kind)) b.source].join('\n').replaceAll(RegExp(r'\([^)\s]*\)|<[^>]*>'), ' '))) == 'es';
  final out = <SpokenPart>[];
  for (final b in blocks) {
    final a = b.start < from ? from : b.start, z = to != null && b.end > to ? to : b.end;
    if (z <= a) continue;
    final whole = a == b.start && z == b.end;
    if (!whole && b.kind == BlockKind.front) continue;
    final s = _Speaker(es, nameOf);
    var t = _join(whole ? s.block(b) : s.blocks(text.substring(a, z)));
    if (!_sayable(t)) continue;
    while (t.length > 700) {
      final cut = t.lastIndexOf(RegExp(r'[.!?;]\s'), 700), sp = t.lastIndexOf(' ', 700), at = cut > 200 ? cut + 1 : (sp > 0 ? sp : 700);
      out.add(SpokenPart(b.start, b.end, t.substring(0, at).trim()));
      t = t.substring(at).trim();
    }
    if (t.isNotEmpty) out.add(SpokenPart(b.start, b.end, t));
  }
  return out;
}

String speakable(String md, {int max = 1200, String? lang, SpokenName? nameOf}) {
  final t = _join(_Speaker((lang ?? Lang.code) == 'es', nameOf).blocks(md));
  if (t.length <= max) return t;
  final cut = t.lastIndexOf(RegExp(r'[.!?]\s'), max);
  return cut > max ~/ 2 ? t.substring(0, cut + 1) : t.substring(0, max);
}

bool _sayable(String t) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t);

String _join(Iterable<String> lines) => lines.map((l) => l.trim()).where(_sayable).map((l) => RegExp(r'[.!?:;,…]$').hasMatch(l) ? l : '$l.').join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();

final _break = RegExp(r'\r\n|\n|\r');
final _mark = RegExp(r'^\s*(?:([-*+])|(\d{1,9})[.)])(?:\s+|$)');
final _box = RegExp(r'^\[([ xX])\]\s+');
final _picture = RegExp(r'\.(png|jpe?g|gif|webp|bmp|svg|heic|avif)$', caseSensitive: false);

class _Speaker {
  _Speaker(this.es, this.nameOf);
  final bool es;
  final SpokenName? nameOf;

  String w(String spanish, String english) => es ? spanish : english;

  List<String> blocks(String md) => [for (final b in splitBlocks(md)) ...block(b)];

  List<String> block(NoteBlock b) => switch (b.kind) {
        BlockKind.front || BlockKind.rule => const [],
        BlockKind.heading => [inline(b.source.trim().replaceFirst(RegExp(r'^#{1,6}\s*'), '').replaceFirst(RegExp(r'\s+#+$'), ''))],
        BlockKind.para => _para(b.source),
        BlockKind.item => _item(b.source),
        BlockKind.table => _table(b.source),
        BlockKind.quote => _quote(b.source),
        BlockKind.fence => [_fence(b.source)],
        BlockKind.math => [_math(b.source.replaceAll(r'$$', ' '))],
        BlockKind.embed => [_embed(b.source.trim())],
        BlockKind.indented => [w('Código', 'Code')],
      };

  List<String> _para(String s) {
    final out = <String>[];
    var hard = true;
    for (final l in s.split(_break)) {
      if (RegExp(r'^\s*(=+|-+)\s*$').hasMatch(l)) continue;
      final def = RegExp(r'^\s*\[(\^?)[^\]]+\]:\s*(.*)$').firstMatch(l);
      if (def != null) {
        if (def[1]!.isNotEmpty) out.add('${w('Nota al pie', 'Footnote')}: ${inline(def[2]!)}');
        hard = true;
        continue;
      }
      if (hard || out.isEmpty) {
        out.add(l);
      } else {
        out.last = '${out.last} ${l.trim()}';
      }
      hard = l.endsWith('  ') || l.endsWith(r'\') || l.trimRight().endsWith('<br>');
    }
    return [for (final l in out) inline(l)];
  }

  List<String> _item(String s) {
    final m = _mark.firstMatch(s);
    if (m == null) return _para(s);
    final rest = s.substring(m.end).split(_break);
    var first = rest.first, head = m[2] == null ? '' : '${m[2]}: ';
    final box = _box.firstMatch(first);
    if (box != null) {
      head += box[1] == ' ' ? w('Pendiente: ', 'To do: ') : w('Hecho: ', 'Done: ');
      first = first.substring(box.end);
    }
    var indent = 1 << 20;
    for (final l in rest.skip(1).where((l) => l.trim().isNotEmpty)) {
      final n = l.length - l.trimLeft().length;
      if (n < indent) indent = n;
    }
    final inner = blocks([first, for (final l in rest.skip(1)) l.length > indent ? l.substring(indent) : l.trimLeft()].join('\n'));
    if (inner.isEmpty) return const [];
    return ['$head${inner.first}', ...inner.skip(1)];
  }

  static List<String> _cells(String l) {
    var t = l.trim();
    if (t.startsWith('|')) t = t.substring(1);
    if (t.endsWith('|') && !t.endsWith(r'\|')) t = t.substring(0, t.length - 1);
    final safe = t.replaceAllMapped(RegExp(r'\[\[[^\]]*\]\]|`[^`]*`|\\\|'), (m) => m[0]!.replaceAll('|', '\u0001'));
    return [for (final c in safe.split('|')) c.replaceAll('\u0001', '|').replaceAll(r'\|', '|').trim()];
  }

  List<String> _table(String s) {
    final ls = s.split(_break);
    final head = [for (final c in _cells(ls.first)) inline(c)], rows = [for (final l in ls.skip(2)) if (l.trim().isNotEmpty) _cells(l)];
    const most = 20;
    return [
      w('Tabla: ${head.where(_sayable).join(', ')}', 'Table: ${head.where(_sayable).join(', ')}'),
      for (final r in rows.take(most))
        [
          for (final (i, c) in r.indexed)
            if (inline(c) case final v when _sayable(v)) i > 0 && i < head.length && _sayable(head[i]) && r.length > 2 ? '${head[i]}: $v' : v,
        ].join(r.length == 2 ? ': ' : ', '),
      if (rows.length > most) w('Y ${rows.length - most} filas más', 'And ${rows.length - most} more rows'),
    ];
  }

  List<String> _quote(String s) {
    final box = QuoteBox.parse(s);
    if (box == null) return blocks([for (final l in s.split(_break)) l.replaceFirst(RegExp(r'^\s*> ?'), '')].join('\n'));
    if (box.columns) return [for (final c in NoteColumns.of(box.title, box.body).cols) ...blocks(c.text)];
    final title = inline(box.title);
    return [_sayable(title) ? title : _callout(box.kind), ...blocks(box.body)];
  }

  String _callout(String k) => switch (k) {
        'tip' || 'hint' || 'consejo' || 'truco' => w('Consejo', 'Tip'),
        'important' || 'importante' => w('Importante', 'Important'),
        'warning' || 'caution' || 'attention' || 'cuidado' || 'aviso' => w('Cuidado', 'Warning'),
        'danger' || 'error' || 'bug' || 'peligro' => w('Peligro', 'Danger'),
        'example' || 'ejemplo' => w('Ejemplo', 'Example'),
        'question' || 'faq' || 'help' || 'pregunta' => w('Pregunta', 'Question'),
        'success' || 'done' || 'check' || 'hecho' => w('Hecho', 'Done'),
        'quote' || 'cite' || 'cita' => w('Cita', 'Quote'),
        'abstract' || 'summary' || 'tldr' || 'resumen' => w('Resumen', 'Overview'),
        'todo' || 'tarea' => w('Por hacer', 'To do'),
        _ => w('Nota', 'Note'),
      };

  String _fence(String s) {
    final ls = s.split(_break);
    final lang = RegExp(r'^\s*[`~]{3,}\s*([^\s`{]*)').firstMatch(ls.first)?[1]?.toLowerCase() ?? '';
    final body = ls.skip(1).where((l) => !RegExp(r'^\s*[`~]{3,}\s*$').hasMatch(l)).join('\n').trim();
    final id = body.split('\n').first.trim();
    String named(String kind, String what) {
      final n = nameOf?.call(kind, id);
      return n == null || !_sayable(n) ? what : '$what: ${inline(n)}';
    }

    return switch (lang) {
      'audio' => w('Nota de voz', 'Voice note'),
      'mermaid' => w('Diagrama', 'Diagram'),
      'book' => named('book', w('Libro', 'Book')),
      'books' => w('Estantería de libros', 'Bookshelf'),
      'db' || 'database' => named('db', w('Base de datos', 'Database')),
      'board' || 'tablero' || 'sketch' || 'canvas' || 'lienzo' => named('sketch', w('Lienzo', 'Canvas')),
      'embed' => _embed('![[$id]]'),
      'math' || 'latex' || 'tex' || 'katex' => _math(body),
      '' || 'text' || 'txt' => w('Código', 'Code'),
      _ => w('Código en ${_code[lang] ?? lang}', '${_code[lang] ?? lang} code'),
    };
  }

  static const _code = {
    'py': 'Python', 'python': 'Python', 'js': 'JavaScript', 'javascript': 'JavaScript', 'ts': 'TypeScript', 'typescript': 'TypeScript', 'kt': 'Kotlin', 'cpp': 'C plus plus', 'c++': 'C plus plus',
    'cs': 'C sharp', 'csharp': 'C sharp', 'rs': 'Rust', 'rb': 'Ruby', 'sh': 'Bash', 'yml': 'YAML', 'ps1': 'PowerShell', 'md': 'Markdown', 'vb': 'Visual Basic',
  };

  String _math(String tex) => spokenMath(tex, es) ?? w('Fórmula', 'Formula');

  String _embed(String s) {
    final inside = RegExp(r'!\[\[([^\]]*)\]\]').firstMatch(s)?[1] ?? s;
    final target = inside.split('|').first.trim();
    if (_picture.hasMatch(target)) return w('Imagen', 'Image');
    final file = RegExp(r'\.[A-Za-z0-9]{2,5}$').hasMatch(target.split('#').first);
    return '${file ? w('Archivo', 'File') : w('Nota incrustada', 'Embedded note')}: ${inline(_target(target))}';
  }

  String _target(String t) {
    final p = t.split('#');
    final name = p.first.split(RegExp(r'[/\\]')).last.replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,5}$'), '');
    return [name, ...p.skip(1)].map((x) => x.replaceFirst('^', '').replaceFirstMapped(RegExp(r'^(?:page|pag|página|p)=(\d+)$'), (m) => '${w('página', 'page')} ${m[1]}').trim()).where((x) => x.isNotEmpty).join(', ');
  }

  String _site(String url) => w('enlace a ', 'link to ') + (Uri.tryParse(url)?.host.replaceFirst('www.', '') ?? '');

  String inline(String s) {
    final kept = <String>[];
    String keep(String t) {
      kept.add(t);
      return '\uE000${kept.length - 1}\uE001';
    }

    var t = s
        .replaceAllMapped(RegExp(r'(`+)(.+?)\1(?!`)'), (m) => keep(_inlineCode(m[2]!)))
        .replaceAllMapped(RegExp(r'\$\$([^$]+)\$\$|\$(?![\s$])([^$\n]+?)(?<!\s)\$'), (m) => keep(' ${_math(m[1] ?? m[2]!)} '))
        .replaceAllMapped(RegExp(r'\\([^\w\s])'), (m) => keep(RegExp(r'[%$&€@+=]').hasMatch(m[1]!) ? m[1]! : ''))
        .replaceAll(RegExp(r'<!--.*?-->|%%.*?%%', dotAll: true), ' ')
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ', ')
        .replaceAllMapped(RegExp(r'<(https?://[^>\s]+)>'), (m) => _site(m[1]!))
        .replaceAll(RegExp(r'</?[A-Za-z][^>\n]*>'), '')
        .replaceAllMapped(RegExp(r'!\[\[[^\]]*\]\]'), (m) => ' ${_embed(m[0]!)} ')
        .replaceAllMapped(RegExp(r'!\[([^\]]*)\]\((?:[^()]|\([^()]*\))*\)'), (m) {
          final alt = m[1]!.split('|').first.trim();
          return ' ${w('Imagen', 'Image')}${!_sayable(alt) || _picture.hasMatch(alt) ? '' : ': $alt'} ';
        })
        .replaceAllMapped(RegExp(r'\[\[([^\]|]*)(?:\|([^\]]*))?\]\]'), (m) => m[2]?.trim().isNotEmpty == true ? m[2]! : _target(m[1]!))
        .replaceAll(RegExp(r'\[\^[^\]\s]+\]'), '')
        .replaceAllMapped(refRe, (m) => _ref(m[2]!, refRawId(m[3]!), m[1]!, m[4] ?? ''))
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\((?:[^()]|\([^()]*\))*\)'), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'\[([^\]]+)\]\[[^\]]*\]'), (m) => m[1]!)
        .replaceAllMapped(RegExp(r'\b(?:https?://|www\.)[^\s)>\]]*[^\s)>\].,;:!?]'), (m) => _site(m[0]!.startsWith('www') ? 'https://${m[0]}' : m[0]!))
        .replaceAllMapped(RegExp(r'(?<![\w/])(?:~|\.{1,2}|[A-Za-z]:)?[/\\](?:[\p{L}\p{N}_.\-]+[/\\])+([\p{L}\p{N}_.\-]*)', unicode: true), (m) => _target(m[1]!))
        .replaceAllMapped(RegExp(r'(?<![\w#/&])#([\p{L}\p{N}_][\p{L}\p{N}_/-]*)', unicode: true), (m) => '${w('etiqueta', 'tag')} ${m[1]!.replaceAll(RegExp(r'[/_-]'), ' ')}')
        .replaceAll(RegExp(r':(?:tiqo-[a-z]+|[a-zA-Z][a-zA-Z0-9]{1,40}):'), ' ')
        .replaceAll(RegExp(r'\{\{|\}\}'), '')
        .replaceAll(RegExp(r'\s*::+\s*'), ': ')
        .replaceAll(RegExp(r'&nbsp;'), ' ')
        .replaceAll(RegExp(r'&(?:amp|#38);'), ' ${w('y', 'and')} ')
        .replaceAll(RegExp(r'&(?:quot|#39|apos|laquo|raquo);'), '')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(_emoji, '');
    t = _signs(t);
    for (var n = 0; n < 3 && t.contains('\uE000'); n++) {
      t = t.replaceAllMapped(RegExp('\uE000(\\d+)\uE001'), (m) => kept[int.parse(m[1]!)]);
    }
    return t.replaceAll(RegExp(r'\s+'), ' ').replaceAllMapped(RegExp(r'\s+([.,;:!?)])'), (m) => m[1]!).replaceAll(RegExp(r',(?:\s*,)+'), ',').replaceAll(RegExp(r'^[\s,;:.]+'), '').trim();
  }

  String _ref(String kind, String id, String label, String mark) => switch (kind) {
        'timer' => w('$id minutos', '$id minutes'),
        'progress' => w('$id por ciento', '$id percent'),
        _ when refNameOf(mark) == RefName.live => nameOf?.call(kind, id) ?? label,
        _ => label,
      };

  static final _emoji = RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{2300}-\u{23FF}\u{25A0}-\u{25FF}\u{E0020}-\u{E007F}\u{FE0E}\u{FE0F}\u{200D}\u{20E3}]', unicode: true);

  String _inlineCode(String c) {
    final words = c.replaceAll(RegExp(r'[^\p{L}\p{N}.,]+', unicode: true), ' ').trim();
    final noise = RegExp(r'[^\p{L}\p{N}\s.,_\-]', unicode: true).allMatches(c).length;
    if (!_sayable(words)) return ' ${w('código', 'code')} ';
    return noise > 3 || words.split(' ').length > 6 ? ' ${w('código', 'code')} ' : words;
  }

  String _signs(String s) => s
      .replaceAllMapped(RegExp(r'\b([CF])#(?![\p{L}\p{N}])', unicode: true), (m) => '${m[1]} sharp')
      .replaceAllMapped(RegExp(r'\b(km|m|cm|kg|g|mg|l)/(h|s|min|m|l)\b(\^?[2²])?'), (m) => '${_unit[m[1]] ?? m[1]} ${w('por', 'per')} ${_per(m[2]!)}${m[3] == null ? '' : w(' al cuadrado', ' squared')}')
      .replaceAllMapped(RegExp(r'\b(\d{4})-(\d\d)-(\d\d)\b|\b(\d{1,2})/(\d{1,2})/(\d{4})\b'), (m) => _date(m[1] ?? m[6]!, int.parse(m[2] ?? m[5]!), int.parse(m[3] ?? m[4]!)))
      .replaceAllMapped(RegExp(r'(\d)\s*/\s*(?=\d)'), (m) => '${m[1]} ${w('de', 'of')} ')
      .replaceAllMapped(RegExp(r'\s*(?:<?[-=]+>|[→⇒➜⟶↔⇔⟷])\s*'), (m) => ', ')
      .replaceAll(RegExp(r'\s*(?:<-+|<==+|[←⇐])\s*'), ', ')
      .replaceAllMapped(RegExp(r'~~|==|\*+|(?<![\p{L}\p{N}])_+|_+(?![\p{L}\p{N}])', unicode: true), (m) => '')
      .replaceAllMapped(RegExp(r'(?<=[\p{L}\p{N})²³])\s*(!=|<=|>=|=)\s*(?=[\p{L}\p{N}(\-])', unicode: true), (m) => ' ${switch (m[1]) { '!=' => w('distinto de', 'not equal to'), '<=' => w('menor o igual que', 'at most'), '>=' => w('mayor o igual que', 'at least'), _ => w('igual a', 'equals') }} ')
      .replaceAllMapped(RegExp(r'(?<=[\p{L}\p{N})])\^\(?(-?[\p{L}\p{N}]+)\)?', unicode: true), (m) => m[1] == '2' ? w(' al cuadrado', ' squared') : w(' elevado a ${m[1]}', ' to the ${m[1]}'))
      .replaceAll(RegExp(r'\s+≈\s*|≈'), ' ${w('aproximadamente', 'about')} ')
      .replaceAll(RegExp(r'≠'), ' ${w('distinto de', 'not equal to')} ')
      .replaceAll(RegExp(r'≤'), ' ${w('menor o igual que', 'at most')} ')
      .replaceAll(RegExp(r'≥'), ' ${w('mayor o igual que', 'at least')} ')
      .replaceAllMapped(RegExp(r'\s<\s*(?=[\p{L}\p{N}])|(?<=[\p{L}\p{N}])<(?=[\d\-])', unicode: true), (m) => ' ${w('menor que', 'less than')} ')
      .replaceAllMapped(RegExp(r'\s>\s*(?=[\p{L}\p{N}])|(?<=[\p{L}\p{N}])>(?=[\d\-])', unicode: true), (m) => ' ${w('mayor que', 'greater than')} ')
      .replaceAll(RegExp(r'\s*[×]\s*'), ' ${w('por', 'times')} ')
      .replaceAll(RegExp(r'\s\+\s'), ' ${w('más', 'plus')} ')
      .replaceAll(RegExp(r'\s*&\s*'), ' ${w('y', 'and')} ')
      .replaceAllMapped(RegExp(r'(?<=(?<![\d\-–])[\d:.,]*\d)\s*[-–]\s*(?=\d[\d:.,]*(?![\d\-–]))'), (m) => ' ${w('a', 'to')} ')
      .replaceAll(RegExp(r'\s+(?:-{1,3}|–|—)\s+|—'), ', ')
      .replaceAll(RegExp(r'\s*[·•|¦]\s*'), ', ')
      .replaceAll(RegExp(r'\s*…'), '…')
      .replaceAllMapped(RegExp(r'[\\/_~^`<>{}\[\]*#]+'), (m) => ' ');

  String _date(String y, int m, int d) {
    if (m < 1 || m > 12) return '$d, $m, $y';
    final name = (es ? _months : _monthsEn)[m - 1];
    return es ? '$d de $name de $y' : '$name $d, $y';
  }

  static const _months = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
  static const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

  Map<String, String> get _unit => es
      ? const {'km': 'kilómetros', 'm': 'metros', 'cm': 'centímetros', 'kg': 'kilos', 'g': 'gramos', 'mg': 'miligramos', 'l': 'litros'}
      : const {'km': 'kilometres', 'm': 'metres', 'cm': 'centimetres', 'kg': 'kilos', 'g': 'grams', 'mg': 'milligrams', 'l': 'litres'};
  String _per(String u) => switch (u) { 'h' => w('hora', 'hour'), 's' => w('segundo', 'second'), 'min' => w('minuto', 'minute'), 'm' => w('metro', 'metre'), _ => w('litro', 'litre') };
}
