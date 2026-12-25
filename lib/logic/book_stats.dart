import 'dart:math';

import '../data/models.dart';
import '../data/vault.dart';

enum ReadTrend { up, same, down }

class BookStats {
  BookStats._(this.days, this.readDays, this.since, this.lastDay);

  factory BookStats.of(Book b, [DateTime? now]) {
    final today = dateOnly(now ?? DateTime.now());
    final all = [
      for (final e in b.log.entries)
        if (DateTime.tryParse(e.key) case final d? when !d.isAfter(today)) (day: dateOnly(d), pages: e.value),
    ]..sort((x, y) => x.day.compareTo(y.day));
    final s = BookStats._([for (final e in all) if (e.pages > 0) e], all.length, all.firstOrNull?.day, all.lastOrNull?.day);
    if (s.days.isEmpty) return s;
    final end = s.days.last.day == today ? today : addDays(today, -1);
    s
      .._weigh(end)
      .._finish(b, today, end);
    return s;
  }

  final List<({DateTime day, int pages})> days;

  final int readDays;
  final DateTime? since, lastDay;

  ReadTrend? trend;
  int thisWeek = 0, weekBefore = 0;
  DateTime? finish;
  int? daysToFinish;

  int get logged => days.fold(0, (a, e) => a + e.pages);
  int get best => days.fold(0, (a, e) => max(a, e.pages));

  int? get perDay => days.length < 2 ? null : max(1, (logged / days.length).round());

  Iterable<({DateTime day, int pages})> _within(DateTime from, DateTime to) => days.where((e) => !e.day.isBefore(from) && !e.day.isAfter(to));

  void _weigh(DateTime end) {
    final now = _within(addDays(end, -6), end), old = _within(addDays(end, -13), addDays(end, -7));
    thisWeek = now.fold(0, (a, e) => a + e.pages);
    weekBefore = old.fold(0, (a, e) => a + e.pages);
    if (now.length < 2 || old.length < 2 || days.length < 5 || days.first.day.isAfter(addDays(end, -13))) return;
    final k = thisWeek / weekBefore;
    trend = k > 1.1 ? ReadTrend.up : (k < .9 ? ReadTrend.down : ReadTrend.same);
  }

  void _finish(Book b, DateTime today, DateTime end) {
    if (b.status != BookStatus.reading || b.left <= 0 || calDays(days.last.day, today) > 14) return;
    final near = _within(addDays(end, -27), end).toList();
    if (near.length < 3) return;
    final pace = near.fold(0, (a, e) => a + e.pages) / (calDays(near.first.day, end) + 1);
    final n = (b.left / pace).ceil();
    if (n > 365) return;
    daysToFinish = n;
    finish = addDays(today, n);
  }

  List<({DateTime day, int pages})> strokes({int most = 21, DateTime? now}) {
    if (days.isEmpty) return const [];
    final today = dateOnly(now ?? DateTime.now()), last = days.last.day;
    final to = calDays(last, today) <= 14 ? today : last;
    final n = (calDays(days.first.day, to) + 1).clamp(7, most), by = {for (final e in days) e.day: e.pages};
    return [for (var i = n - 1; i >= 0; i--) (day: addDays(to, -i), pages: by[addDays(to, -i)] ?? 0)];
  }
}

extension NotePage on Book {
  void noteAt(int to, [DateTime? now]) {
    final next = to.clamp(0, pages > 0 ? pages : 99999), k = dayKey(now ?? DateTime.now());
    if (page == 0 && this.log.isEmpty) {
      if (next > 0) readAt = now ?? DateTime.now();
      page = next;
      return;
    }
    if (next >= page) return readTo(next, now);
    final kept = (this.log[k] ?? 0) - (page - next);
    kept > 0 ? this.log[k] = kept : this.log.remove(k);
    page = next;
  }

  void noteEnd([DateTime? now]) {
    if (pages <= 0) return;
    final best = this.log.values.fold(0, max);
    if (left > 0 && left <= best * 2) return readTo(pages, now);
    if (left > 0) readOn(now ?? DateTime.now());
    page = pages;
  }
}
