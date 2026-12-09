import '../data/app_state.dart';
import '../data/models.dart';
import 'ics.dart';
import 'net/net.dart';
import '../app/lang.dart';

(DateTime, DateTime) _window() {
  final now = DateTime.now();
  return (DateTime(now.year, now.month - 2, 1), DateTime(now.year + 1, now.month + 1, 1));
}

int loadIcsInto(CalSource c, String raw) {
  final (from, to) = _window();
  final items = expandIcs(parseIcs(raw), c.id, c.color, from, to);
  AppState.instance.replaceEvents(c, items);
  return items.length;
}

Future<String?> syncSource(CalSource c) async {
  if (c.url.isEmpty) return tr('This calendar was imported from a file', 'Este calendario se importó de un archivo');
  final (code, body) = await getText(c.url);
  if (code != 200) return code == 0 ? tr('No connection: $body', 'Sin conexión: $body') : tr('The server replied $code', 'El servidor respondió $code');
  if (!body.contains('BEGIN:VCALENDAR')) return tr('The address doesn\'t return an .ics calendar', 'La dirección no devuelve un calendario .ics');
  loadIcsInto(c, body);
  return null;
}

Future<void> syncStale({Duration maxAge = const Duration(hours: 6)}) async {
  final s = AppState.instance;
  for (final c in s.sources.values.toList()) {
    if (c.url.isEmpty) continue;
    if (c.synced != null && DateTime.now().difference(c.synced!) < maxAge) continue;
    await syncSource(c);
  }
}
