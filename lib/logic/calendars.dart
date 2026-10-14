import '../data/app_state.dart';
import '../data/models.dart';
import 'ics.dart';
import 'net/net.dart';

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
  if (c.url.isEmpty) return 'Este calendario se importó de un archivo';
  final (code, body) = await getText(c.url);
  if (code != 200) return code == 0 ? 'Sin conexión: $body' : 'El servidor respondió $code';
  if (!body.contains('BEGIN:VCALENDAR')) return 'La dirección no devuelve un calendario .ics';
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
