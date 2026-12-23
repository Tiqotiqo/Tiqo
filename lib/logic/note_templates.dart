import 'package:intl/intl.dart';

import '../app/lang.dart';
import '../data/vault.dart';

bool isTemplateFolder(String folder) => const {'templates', 'plantillas'}.contains(folder.split('/').first.trim().toLowerCase());

String get templateFolder => Vault.instance.folders.where(isTemplateFolder).firstOrNull ?? tr('Templates', 'Plantillas');

List<Note> noteTemplates() => [
      for (final n in Vault.instance.notes.values)
        if (isTemplateFolder(n.folder) && n.title.trim().isNotEmpty) n,
    ]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

Note saveAsNoteTemplate(Note n) {
  final v = Vault.instance;
  final base = tr('${n.title.trim().isEmpty ? 'Note' : n.title.trim()} template', 'Plantilla ${n.title.trim().isEmpty ? 'de nota' : n.title.trim()}');
  var title = base;
  for (var i = 2; v.byTitle(title) != null; i++) {
    title = '$base $i';
  }
  return v.newNote(title: title, body: n.body, folder: templateFolder);
}

final _slot = RegExp(r'\{\{\s*(date|fecha|time|hora|title|título|titulo|cursor)\s*(?::([^{}\n]{1,40}))?\}\}', caseSensitive: false);

final _token = RegExp(r"\[([^\]]*)\]|YYYY|YY|dddd|ddd|DD|D|MMMM|MMM|MM|M|HH|H|hh|h|mm|m|ss|s|A|a|[a-zA-ZÀ-ÿ']+|[^a-zA-ZÀ-ÿ'\[]+");

String _stamp(DateTime at, String pattern) {
  String f(String p) => DateFormat(p, Lang.code).format(at);
  return pattern.replaceAllMapped(_token, (m) => switch (m[0]!) {
        _ when m[1] != null => m[1]!,
        'YYYY' => f('yyyy'),
        'YY' => f('yy'),
        'dddd' => f('EEEE'),
        'ddd' => f('EEE'),
        'DD' => f('dd'),
        'D' => f('d'),
        final x && ('MMMM' || 'MMM' || 'MM' || 'M' || 'HH' || 'H' || 'hh' || 'h' || 'mm' || 'm' || 'ss' || 's') => f(x),
        'A' || 'a' => f('a'),
        final x => x,
      });
}

String fillTemplate(String body, {required String title, DateTime? now}) {
  final at = now ?? DateTime.now();
  var mark = body.contains('‸');
  final out = body.replaceAllMapped(_slot, (m) {
    final how = m[2]?.trim();
    switch (m[1]!.toLowerCase()) {
      case 'date' || 'fecha':
        return how == null ? DateFormat(Lang.es ? "d 'de' MMMM 'de' y" : 'MMMM d, y', Lang.code).format(at) : _stamp(at, how);
      case 'time' || 'hora':
        return _stamp(at, how ?? 'HH:mm');
      case 'cursor':
        if (mark) return '';
        mark = true;
        return '‸';
      default:
        return title;
    }
  });
  return mark ? out : '${out.trimRight()}‸';
}
