const refKinds = ['book', 'sketch', 'board', 'task', 'list', 'habit', 'subject', 'exam', 'cards', 'count', 'event', 'class', 'db', 'file', 'note', 'chat', 'project', 'focus', 'timer', 'progress'];

final refRe = RegExp('\\[([^\\]\\n]*)\\]\\(tiqo-(${refKinds.join('|')}):([^)#@\\s]+)(#[a-z]*(?:\\.[a-z]+)?)?(?:@(\\d+))?\\)');

final _codeOrRef = RegExp('`[^`\\n]*`|${refRe.pattern}');

enum RefForm { small, big, text, block }

enum RefName { live, folder, own }

const _formWords = {RefForm.small: 'small', RefForm.big: 'big', RefForm.text: 'name'};

RefForm? refFormOf(String mark) => switch (mark.replaceFirst('#', '').split('.').first) { 'small' => RefForm.small, 'big' => RefForm.big, 'name' => RefForm.text, _ => null };

RefName refNameOf(String mark) => mark.endsWith('.folder') ? RefName.folder : (mark.endsWith('.own') ? RefName.own : RefName.live);

String refId(String id) => Uri.encodeComponent(id).replaceAll('(', '%28').replaceAll(')', '%29');

String refRawId(String id) {
  try {
    return Uri.decodeComponent(id);
  } catch (_) {
    return id;
  }
}

String refLink(String kind, String id, String title, {RefForm? form, RefName name = RefName.live}) {
  final t = title.replaceAll(RegExp(r'[\[\]\r\n`]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final tail = name == RefName.live ? '' : '.${name.name}';
  final mark = form == null && tail.isEmpty ? '' : '#${_formWords[form] ?? ''}$tail';
  return '[${t.isEmpty ? '…' : t}](tiqo-$kind:${refId(id)}$mark)';
}

Iterable<RegExpMatch> _refs(String source) => _codeOrRef.allMatches(source).where((m) => m[2] != null);

String numberRefs(String source) {
  if (!source.contains('](tiqo-')) return source;
  var n = 0;
  return source.replaceAllMapped(_codeOrRef, (m) => m[2] == null ? m[0]! : '[${m[1]}](tiqo-${m[2]}:${m[3]}${m[4] ?? ''}@${n++})');
}

bool onlyBooks(String source) {
  final s = source.trim();
  return s.contains('](tiqo-book:') && s.replaceAllMapped(refRe, (m) => m[2] == 'book' && refFormOf(m[4] ?? '') == null ? '' : '·').trim().isEmpty;
}

bool onlyRefs(String line) => line.contains('](tiqo-') && line.replaceAll(refRe, '').trim().isEmpty;

String? refBlock(String kind, String id, String title) => switch (kind) {
      'book' || 'sketch' || 'board' || 'db' => '```$kind\n$id\n```',
      'note' => '![[$title]]',
      _ => null,
    };

String withRefForm(String source, int index, RefForm form, {RefName? name, String? title}) {
  final m = _refs(source).elementAtOrNull(index);
  if (m == null) return source;
  final kind = m[2]!, id = refRawId(m[3]!), t = title ?? m[1]!, n = name ?? refNameOf(m[4] ?? '');
  String piece(RefForm f) => f == RefForm.block ? refBlock(kind, id, t) ?? refLink(kind, id, t, form: RefForm.big, name: n) : refLink(kind, id, t, form: f, name: n);
  final whole = source.trim() == m[0], big = form == RefForm.big || form == RefForm.block;
  if (whole) return piece(form);
  if (!big || form == RefForm.big && onlyRefs(source)) return source.replaceRange(m.start, m.end, piece(form));
  return '${source.replaceRange(m.start, m.end, piece(RefForm.text)).trimRight()}\n\n${piece(form)}';
}

String withRefName(String source, int index, RefName name, String title) {
  final m = _refs(source).elementAtOrNull(index);
  if (m == null) return source;
  return source.replaceRange(m.start, m.end, refLink(m[2]!, refRawId(m[3]!), title, form: refFormOf(m[4] ?? ''), name: name));
}

String withRefId(String source, int index, String id, String title) {
  final m = _refs(source).elementAtOrNull(index);
  return m == null ? source : source.replaceRange(m.start, m.end, refLink(m[2]!, id, title));
}

String plainRefs(String text, [String? Function(String kind, String id, String title, RefForm? form)? say]) =>
    text.replaceAllMapped(refRe, (m) => say?.call(m[2]!, refRawId(m[3]!), m[1]!, refFormOf(m[4] ?? '')) ?? m[1]!);
