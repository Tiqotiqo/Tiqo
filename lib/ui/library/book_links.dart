import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../common.dart';
import '../kit.dart';
import '../pickers.dart';
import 'library_view.dart';

final bookFocus = ValueNotifier<String?>(null);

void openBook(String id) {
  Nav.instance.go(Dest.library);
  bookFocus.value = id;
}

/// A text card that only holds a book, written the same way as in a note.
String bookFence(Book b) => '```book\n${b.id}\n```';

String? fencedBook(String text) => RegExp(r'^```book\s+(\S+)\s+```$').firstMatch(text.trim())?.group(1);

Future<Book?> addBook(BuildContext context) async {
  final before = Vault.instance.books.keys.toSet();
  await editBook(context, null);
  return Vault.instance.books.values.where((b) => !before.contains(b.id)).firstOrNull;
}

Future<Book?> pickBook(BuildContext context) async {
  final q = TextEditingController();
  final all = Vault.instance.books.values.toList()
    ..sort((a, b) {
      final r = (b.status == BookStatus.reading ? 1 : 0) - (a.status == BookStatus.reading ? 1 : 0);
      return r != 0 ? r : b.updated.compareTo(a.updated);
    });
  final r = await showSqDialog<Object>(
    context,
    width: 440,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final f = q.text.trim().toLowerCase();
      final list = all.where((b) => '${b.title} ${b.author}'.toLowerCase().contains(f)).toList();
      return Padding(
        padding: const EdgeInsets.all(Sp.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Choose a book', 'Elige un libro'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.md),
          if (all.length > 5) ...[Field(controller: q, hint: tr('Title or author', 'Título o autor'), icon: Ic.search, autofocus: !touchUI(ctx), onChanged: (_) => set(() {})), const SizedBox(height: Sp.sm)],
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(Sp.lg),
                      child: Text(all.isEmpty ? tr('Your library is still empty', 'Tu biblioteca aún está vacía') : tr('No book with that name', 'Ningún libro con ese nombre'), textAlign: TextAlign.center, style: const TextStyle(color: C.faint, fontSize: Fs.sm)),
                    )
                  : EdgeFade(
                      top: 24,
                      bottom: 44,
                      child: ListView.builder(shrinkWrap: true, itemCount: list.length, itemBuilder: (_, i) => BookRow(book: list[i], onTap: () => Navigator.pop(ctx, list[i]))),
                    ),
            ),
          ),
          const SizedBox(height: Sp.md),
          Align(alignment: Alignment.centerLeft, child: Btn(tr('New book', 'Nuevo libro'), icon: Ic.plus, onTap: () => Navigator.pop(ctx, true))),
        ]),
      );
    }),
  );
  Future.delayed(const Duration(milliseconds: 600), q.dispose);
  if (r is Book) return r;
  return r == true && context.mounted ? addBook(context) : null;
}

class BookRow extends StatelessWidget {
  const BookRow({super.key, required this.book, required this.onTap});
  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.md,
        padding: const EdgeInsets.all(Sp.sm),
        builder: (_) => Row(children: [
          SizedBox(width: 38, height: 50, child: BookCover(book: book)),
          const SizedBox(width: Sp.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(bookName(book), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text)),
              const SizedBox(height: 2),
              Text([if (book.author.isNotEmpty) book.author, bookStatusLabel(book.status)].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint)),
            ]),
          ),
        ]),
      );
}

Task? readingPlan(Book b) => AppState.instance.tasks.values.where((t) => t.bookId == b.id && t.isOpen && !t.inTrash && t.recurrence != null).firstOrNull;

void endPlan(BuildContext context, Book b) {
  final t = readingPlan(b);
  if (t == null) return;
  AppState.instance.trash([t]);
  toast(context, tr('Its reading time is off the calendar', 'Su rato de lectura ya no está en el calendario'), undo: true);
}

DateTime firstReading(Set<int> days, int minute, DateTime now) {
  for (var i = 0; i < 8; i++) {
    final at = DateTime(now.year, now.month, now.day + i, 0, minute);
    if (at.isAfter(now) && (days.isEmpty || days.contains(at.weekday))) return at;
  }
  return now;
}

String planLine(Task t) {
  final days = t.recurrence!.weekdays;
  final when = days.isEmpty || days.length == 7 ? tr('Every day', 'Cada día') : [for (final d in [...days]..sort()) _dayName(d)].join(', ');
  return '$when · ${fmtTime(t.due!)}';
}

String _dayName(int d) => DateFormat.E(Lang.code).format(DateTime(2024, 1, d)).replaceAll('.', '');

Future<void> planReading(BuildContext context, Book b) async {
  final old = readingPlan(b);
  final days = {...?old?.recurrence?.weekdays};
  if (days.isEmpty) days.addAll([1, 2, 3, 4, 5, 6, 7]);
  var minute = old?.due == null ? 21 * 60 + 30 : old!.due!.hour * 60 + old.due!.minute;
  final r = await showSqDialog<String>(
    context,
    width: 420,
    scroll: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.all(Sp.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Time to read', 'Un rato para leer'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: Sp.xs),
          Text(tr('It goes on your calendar and reminds you. Ticking it off counts as a day read.', 'Sale en tu calendario y te avisa. Al marcarlo cuenta como día leído.'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, height: 1.45)),
          dialogLabel(tr('Days', 'Días')),
          Row(spacing: Sp.xs, children: [
            for (var d = 1; d <= 7; d++)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: days.contains(d),
                  label: DateFormat.EEEE(Lang.code).format(DateTime(2024, 1, d)),
                  excludeSemantics: true,
                  child: Hover(
                    onTap: () => set(() => days.contains(d) ? (days.length > 1 ? days.remove(d) : null) : days.add(d)),
                    r: R.md,
                    padding: EdgeInsets.symmetric(vertical: touchUI(ctx) ? Sp.md : Sp.sm),
                    color: days.contains(d) ? C.s7 : Colors.transparent,
                    builder: (h) => Center(
                      child: Text(Lang.es ? 'LMXJVSD'[d - 1] : 'MTWTFSS'[d - 1], style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: days.contains(d) || h ? C.text : C.faint)),
                    ),
                  ),
                ),
              ),
          ]),
          dialogLabel(tr('Time', 'Hora')),
          Align(
            alignment: Alignment.centerLeft,
            child: Btn(fmtTime(DateTime(2024, 1, 1, 0, minute)), icon: Ic.clock, onTap: () async {
              final t = await pickTimeSq(context: ctx, initialTime: TimeOfDay(hour: minute ~/ 60, minute: minute % 60));
              if (t != null && ctx.mounted) set(() => minute = t.hour * 60 + t.minute);
            }),
          ),
          if (old != null) ...[
            const SizedBox(height: Sp.lg),
            Align(alignment: Alignment.centerLeft, child: Btn(tr('Take it off the calendar', 'Quitarlo del calendario'), icon: Ic.trash2, dense: true, danger: true, onTap: () => Navigator.pop(ctx, 'off'))),
          ],
          const SizedBox(height: Sp.xl),
          dialogActions(ctx, ok: tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, 'save')),
        ]),
      ),
    ),
  );
  if (r == null || !context.mounted) return;
  if (r == 'off') return endPlan(context, b);
  final s = AppState.instance;
  final some = days.length == 7 ? const <int>[] : (days.toList()..sort());
  void fill(Task t) {
    t
      ..bookId = b.id
      ..due = firstReading(some.toSet(), minute, DateTime.now())
      ..hasTime = true
      ..duration ??= 30
      ..recurrence = Recurrence(freq: some.isEmpty ? RepeatFreq.daily : RepeatFreq.weekly, weekdays: some);
    if (t.reminders.isEmpty) t.reminders = [0];
  }

  if (old != null) {
    s.update(old, fill);
  } else {
    final now = DateTime.now();
    final t = Task(id: newId(), createdAt: now, updatedAt: now, title: tr('Read ${bookName(b)}', 'Leer ${bookName(b)}'));
    fill(t);
    s.addTask(t);
  }
  toast(context, tr('It\'s on your calendar', 'Ya está en tu calendario'));
}

String readingLine(Book b, [DateTime? now]) {
  final today = dateOnly(now ?? DateTime.now());
  final here = b.log[dayKey(today)];
  if (here != null) return here > 0 ? (here == 1 ? tr('1 page today', '1 página hoy') : tr('$here pages today', '$here páginas hoy')) : tr('Read today', 'Hoy has leído');
  final last = b.lastRead;
  if (last == null) return '';
  final n = calDays(last, today);
  if (n <= 0) return tr('Started today', 'Empezado hoy');
  return n == 1 ? tr('Last read yesterday', 'Lo último, ayer') : tr('Last read $n days ago', 'Hace $n días que no lo abres');
}

/// Two weeks of reading as a row of dots: the more pages, the brighter.
class ReadingDots extends StatelessWidget {
  const ReadingDots(this.book, {super.key, this.days = 14});
  final Book book;
  final int days;

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());
    final keys = [for (var i = days - 1; i >= 0; i--) dayKey(addDays(today, -i))];
    final top = keys.fold(1, (a, k) => max(a, book.log[k] ?? 0));
    final read = keys.where(book.log.containsKey).length;
    return Semantics(
      label: tr('$read of the last $days days with reading', '$read de los últimos $days días con lectura'),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final k in keys)
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(shape: BoxShape.circle, color: switch (book.log[k]) { null => C.s6, final n => Color.lerp(C.ghost, C.text, .25 + .75 * n / top) }),
          ),
      ]),
    );
  }
}

List<Book> readingNow() => Vault.instance.books.values.where((b) => b.status == BookStatus.reading).toList()..sort((a, b) => (b.lastRead ?? b.added).compareTo(a.lastRead ?? a.added));

class ReadingCard extends StatelessWidget {
  const ReadingCard({super.key, required this.book, this.color = C.s2});
  final Book book;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final b = book;
    return Hover(
      onTap: () => openBook(b.id),
      r: R.xl,
      color: color,
      scale: .99,
      padding: const EdgeInsets.all(Sp.lg),
      builder: (_) => Row(children: [
        SizedBox(width: 76, height: 102, child: BookCover(book: b)),
        const SizedBox(width: Sp.lg),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(bookName(b), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, height: 1.2)),
            const SizedBox(height: 3),
            Text([if (b.pages > 0) tr('Page ${b.page} of ${b.pages}', 'Página ${b.page} de ${b.pages}'), readingLine(b)].where((s) => s.isNotEmpty).join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, height: 1.35)),
            const SizedBox(height: Sp.md),
            Wrap(spacing: Sp.md, runSpacing: Sp.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Btn(tr('Update page', 'Actualizar página'), icon: Ic.bookmark, dense: true, onTap: () => logPage(context, b)),
              ReadingDots(b),
            ]),
          ]),
        ),
      ]),
    );
  }
}
