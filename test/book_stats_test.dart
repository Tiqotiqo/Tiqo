import 'package:flutter_test/flutter_test.dart';
import 'package:tiqo/data/models.dart';
import 'package:tiqo/data/vault.dart';
import 'package:tiqo/logic/book_stats.dart';

final _today = DateTime(2026, 3, 20, 18);

Book _book(List<int?> pages, {int page = 100, int total = 300, BookStatus status = BookStatus.reading}) => Book(
      id: 'a',
      pages: total,
      page: page,
      status: status,
      log: {for (final (i, n) in pages.indexed) if (n != null) dayKey(addDays(_today, i - pages.length + 1)): n},
    );

void main() {
  test('sin lecturas no se inventa nada', () {
    final s = BookStats.of(_book([]), _today);
    expect((s.perDay, s.trend, s.finish, s.readDays, s.strokes(now: _today).length), (null, null, null, 0, 0));
  });

  test('con uno o dos días no hay ritmo ni tendencia', () {
    final one = BookStats.of(_book([20]), _today), two = BookStats.of(_book([20, 10]), _today);
    expect((one.perDay, one.trend, one.finish), (null, null, null));
    expect((two.perDay, two.trend, two.finish), (15, null, null));
  });

  test('la media cuenta solo los días con páginas', () {
    final s = BookStats.of(_book([10, null, 0, 20, 30]), _today);
    expect((s.perDay, s.readDays, s.logged, s.best), (20, 4, 60, 30));
  });

  test('el final sale del ritmo de verdad, con sus días de descanso', () {
    final s = BookStats.of(_book([20, null, 20, null, null, 20]), _today);
    expect((s.daysToFinish, s.finish), (20, DateTime(2026, 4, 9)));
    expect(BookStats.of(_book([20, 20, 20], status: BookStatus.finished), _today).finish, isNull);
    expect(BookStats.of(_book([20, 20, 20], total: 0), _today).finish, isNull);
  });

  test('si hace mucho que no se abre, no hay fecha', () {
    expect(BookStats.of(_book([20, 20, 20, for (var i = 0; i < 15; i++) null]), _today).finish, isNull);
  });

  test('hoy sin leer no baja el ritmo', () {
    final s = BookStats.of(_book([20, 20, 20, null]), _today);
    expect(s.daysToFinish, 10);
  });

  test('la tendencia compara dos semanas enteras', () {
    List<int?> weeks(int a, int b) => [a, null, a, null, a, null, null, b, null, b, null, b, null, b];
    expect(BookStats.of(_book([5, ...weeks(10, 20)]), _today).trend, ReadTrend.up);
    expect(BookStats.of(_book([5, ...weeks(20, 10)]), _today).trend, ReadTrend.down);
    expect(BookStats.of(_book([10, ...weeks(20, 15)]), _today).trend, ReadTrend.same);
    expect(BookStats.of(_book([10, 10, 10, null, 30, 30, 30, 30]), _today).trend, isNull);
  });

  test('las pinceladas llegan a hoy, o a la última lectura si queda lejos', () {
    final near = BookStats.of(_book([10, null, 30]), _today).strokes(now: _today);
    expect((near.length, near.last.day, near.last.pages), (7, dateOnly(_today), 30));
    final far = BookStats.of(_book([10, 12, for (var i = 0; i < 40; i++) null]), _today).strokes(now: _today);
    expect((far.last.day, far.last.pages), (dateOnly(addDays(_today, -40)), 12));
    expect(BookStats.of(_book([for (var i = 0; i < 60; i++) 5]), _today).strokes(now: _today).length, 21);
  });

  test('la primera página apuntada es la salida, no una lectura', () {
    final b = Book(id: 'a', pages: 300, status: BookStatus.reading)..noteAt(212, _today);
    expect((b.page, b.log.length), (212, 0));
    b.noteAt(230, _today);
    expect(b.log[dayKey(_today)], 18);
    b.noteAt(220, _today);
    expect((b.page, b.log[dayKey(_today)]), (220, 8));
    b.noteAt(100, _today);
    expect((b.page, b.log.length), (100, 0));
    b.noteAt(900, _today);
    expect(b.page, 300);
  });

  test('terminar de golpe no infla la media ni el mejor día', () {
    Book at(int page) => Book(id: 'a', pages: 300, page: page, status: BookStatus.reading, log: {dayKey(addDays(_today, -1)): 20});
    final jump = at(100)..noteEnd(_today);
    expect((jump.page, jump.log[dayKey(_today)], BookStats.of(jump, _today).best), (300, 0, 20));
    final close = at(270)..noteEnd(_today);
    expect((close.page, close.log[dayKey(_today)]), (300, 30));
  });
}
