import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/logic/nlp.dart';
import 'package:tiqo/logic/recurrence.dart';

void main() {
  final now = DateTime(2026, 11, 22, 10, 0);

  test('mañana a las 17 con etiqueta y prioridad', () {
    final p = parseQuick('Llamar a Ana mañana a las 17 #trabajo !alta', now);
    expect(p.title, 'Llamar a Ana');
    expect(p.due, DateTime(2026, 11, 23, 17, 0));
    expect(p.hasTime, true);
    expect(p.tags, ['trabajo']);
    expect(p.priority, Priority.high);
  });

  test('por la mañana no es mañana', () {
    final p = parseQuick('Correr por la mañana', now);
    expect(p.title, 'Correr');
    expect(p.due, DateTime(2026, 11, 23, 9, 0));
  });

  test('pasado mañana', () {
    final p = parseQuick('Dentista pasado mañana', now);
    expect(p.due, DateTime(2026, 11, 24));
    expect(p.hasTime, false);
  });

  test('día de la semana', () {
    final p = parseQuick('Reunión el viernes 10:30', now);
    expect(p.title, 'Reunión');
    expect(p.due, DateTime(2026, 11, 27, 10, 30));
  });

  test('fecha con mes', () {
    expect(parseQuick('Cumple 3 de enero', now).due, DateTime(2027, 1, 3));
    expect(parseQuick('Pay rent dec 1st', now).due, DateTime(2026, 12, 1));
    expect(parseQuick('Algo 25/12', now).due, DateTime(2026, 12, 25));
  });

  test('en 3 días e inglés', () {
    expect(parseQuick('Algo en 3 días', now).due, DateTime(2026, 11, 25));
    final p = parseQuick('Gym tomorrow at 7pm', now);
    expect(p.title, 'Gym');
    expect(p.due, DateTime(2026, 11, 23, 19));
  });

  test('repeticiones', () {
    final a = parseQuick('Regar plantas cada lunes y jueves', now);
    expect(a.title, 'Regar plantas');
    expect(a.recurrence!.freq, RepeatFreq.weekly);
    expect(a.recurrence!.weekdays, [1, 4]);
    expect(a.due, DateTime(2026, 11, 23));
    final b = parseQuick('Leer cada día a las 22', now);
    expect(b.recurrence!.freq, RepeatFreq.daily);
    expect(b.due, DateTime(2026, 11, 22, 22));
    final c = parseQuick('Backup cada 2 semanas', now);
    expect(c.recurrence!.interval, 2);
  });

  test('lista', () {
    final p = parseQuick('Comprar pan ~compra', now, listNames: ['Compra', 'Trabajo']);
    expect(p.listName, 'Compra');
    expect(p.title, 'Comprar pan');
  });

  test('avisos', () {
    final p = parseQuick('Dentista mañana a las 10 aviso 30m recuérdame 1 día antes', now);
    expect(p.reminders, [30, 1440]);
    expect(p.title, 'Dentista');
    expect(p.hasTime, isTrue);
  });

  test('hora pasada va a mañana', () {
    expect(parseQuick('Algo a las 8', now).due, DateTime(2026, 11, 23, 8));
  });

  test('recurrencias', () {
    const w = Recurrence(freq: RepeatFreq.weekly, weekdays: [1, 4]);
    expect(nextOccurrence(w, DateTime(2026, 11, 23)), DateTime(2026, 11, 26));
    expect(nextOccurrence(w, DateTime(2026, 11, 26)), DateTime(2026, 11, 30));
    const m = Recurrence(freq: RepeatFreq.monthly);
    expect(nextOccurrence(m, DateTime(2026, 1, 31)), DateTime(2026, 2, 28));
    const wd = Recurrence(freq: RepeatFreq.weekdays);
    expect(nextOccurrence(wd, DateTime(2026, 11, 27)), DateTime(2026, 11, 30));
  });

  group('dueWords se vuelve a entender', () {
    for (final es in [true, false]) {
      for (final (due, time) in [
        (DateTime(2026, 11, 22), false),
        (DateTime(2026, 11, 23, 17), true),
        (DateTime(2026, 11, 24, 9, 30), true),
        (DateTime(2026, 11, 27), false),
        (DateTime(2026, 12, 25, 18, 5), true),
        (DateTime(2027, 3, 1), false),
        (DateTime(2028, 1, 15), false),
        (DateTime(2026, 11, 10), false),
      ]) {
        test('${es ? 'es' : 'en'} $due', () {
          final w = dueWords(due, time, now, es: es);
          final p = parseQuick('Algo $w', now);
          expect(p.due, due, reason: w);
          expect(p.hasTime, time, reason: w);
          expect(p.title, 'Algo', reason: w);
        });
      }
    }
  });

  test('prioridad y lista escritas se vuelven a entender', () {
    for (final pr in [Priority.high, Priority.medium, Priority.low]) {
      expect(parseQuick('Algo ${priorityWord(pr, es: true)}', now).priority, pr);
      expect(parseQuick('Algo ${priorityWord(pr, es: false)}', now).priority, pr);
    }
    expect(parseQuick('Algo ${listWord('Rediseño web')}', now, listNames: ['Rediseño web']).listName, 'Rediseño web');
    expect(listWord('Café ☕'), isNull);
  });
}

