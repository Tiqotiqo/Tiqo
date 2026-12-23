import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/recurrence.dart';
import '../../logic/reminders.dart';
import '../common.dart';
import '../kit.dart';
import '../library/book_links.dart';
import '../library/library_view.dart' show bookName;
import '../pickers.dart';
import 'due_picker.dart';
import 'task_actions.dart';
import 'task_extras.dart';
import 'task_fx.dart';

class TaskSays extends StatelessWidget {
  const TaskSays({super.key, required this.task, this.onSubtask, this.onDependency, this.onFile});
  final Task task;
  final VoidCallback? onSubtask;
  final VoidCallback? onDependency;
  final VoidCallback? onFile;

  static String _day(DateTime d) => DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', '');
  static String _low(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final t = task;
    final now = DateTime.now();
    final list = s.listOf(t);
    final habit = t.habitId == null ? null : s.habits[t.habitId];
    final book = t.bookId == null ? null : Vault.instance.books[t.bookId];
    final section = list?.sections.where((x) => x.id == t.sectionId).firstOrNull;
    final phone = !Nav.instance.wide;
    final size = phone ? 17.0 : Fs.lg;
    final out = <InlineSpan>[];
    WidgetSpan Function(String)? last;
    void say(String x) {
      if (last != null && RegExp(r'^[,.]').hasMatch(x)) {
        out.last = last!(x[0]);
        x = x.substring(1);
      }
      last = null;
      if (x.isNotEmpty) out.add(TextSpan(text: x));
    }

    void fact(String text, void Function(BuildContext) tap, {IconData? icon, Color? dot, Color? color, String? tip}) {
      last = (tail) => WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: _Fact(text, tap, icon: icon, dot: dot, color: color ?? C.text, size: size, tip: tip, tail: tail),
          );
      out.add(last!(''));
    }

    if (!t.isNote) {
      final stage = s.stageOf(t);
      fact(
        t.status == TaskStatus.wontDo ? tr('Won\'t do', 'No se hará') : [tr('To do', 'Por hacer'), tr('In progress', 'En curso'), tr('Done', 'Hecha')][stage],
        (c) => _stage(c, t, stage),
        color: stage == 0 ? C.text2 : C.text,
        tip: tr('Change status', 'Cambiar estado'),
      );
      if (t.due == null) {
        say(tr(', with ', ', '));
        fact(tr('no date', 'sin fecha'), (c) => editDue(c, [t]), color: C.muted);
      } else {
        say(tr(', due ', ', para '));
        fact(_low(fmtDue(t, now)), (c) => editDue(c, [t]), color: t.isOverdue(now) ? C.late : C.text);
      }
      if (t.duration != null) {
        say(tr(', for ', ', durante '));
        fact(fmtLength(t.duration!), (c) => editDue(c, [t]));
      }
      say(tr(', in ', ', en '));
    } else {
      say(tr('A note in ', 'Una nota en '));
    }
    fact(list?.name ?? tr('Inbox', 'Bandeja de entrada'), (c) => _list(c, t), dot: list?.colorValue);
    if (list != null && list.sections.isNotEmpty) {
      say(' / ');
      fact(section?.name ?? tr('no section', 'sin sección'), (c) => _section(c, t, list), color: section == null ? C.muted : C.text);
    }
    say('.');
    if (t.priority != Priority.none) {
      say(tr(' ', ' Prioridad '));
      fact(Lang.es ? priorityNames[t.priority]!.toLowerCase() : priorityNames[t.priority]!, (c) => _priority(c, t), icon: IcF.flag, color: C.text, dot: null, tip: tr('Change priority', 'Cambiar prioridad'));
      say(tr(' priority.', '.'));
    }
    if (t.tags.isNotEmpty) {
      say(tr(' Tagged ', ' Con '));
      for (final (i, tag) in t.tags.indexed) {
        if (i > 0) say(i == t.tags.length - 1 ? tr(' and ', ' y ') : ', ');
        fact(tag, (c) => _tag(c, t, tag), dot: tagColor(tag));
      }
      say('.');
    }
    if (t.recurrence != null) {
      say(tr(' Repeats ', ' Se repite '));
      fact(_low(describeRecurrence(t.recurrence!)), (c) => repeat(c, t));
      say('.');
    }
    if (t.due != null && t.reminders.isNotEmpty) {
      say(tr(' I\'ll remind you ', ' Te aviso '));
      for (final (i, m) in t.reminders.indexed) {
        if (i > 0) say(i == t.reminders.length - 1 ? tr(' and ', ' y ') : ', ');
        fact(_low(describeReminder(m, allDay: !t.hasTime)), (c) => _bell(c, t, m));
      }
      say('.');
    }
    if (t.start != null) {
      say(tr(' Starts ', ' Empieza el '));
      fact(_day(t.start!), (c) => _start(c, t));
      say('.');
    }
    if (t.estimate > 0) {
      say(tr(' Should take ', ' Calculas '));
      fact(fmtLength(t.estimate * 25), (c) => _estimate(c, t));
      say(t.focusMinutes > 0 ? tr(', ${fmtLength(t.focusMinutes)} in.', ' y llevas ${fmtLength(t.focusMinutes)}.') : '.');
    } else if (t.focusMinutes > 0) {
      say(tr(' ${fmtLength(t.focusMinutes)} of focus so far.', ' Llevas ${fmtLength(t.focusMinutes)} de foco.'));
    }
    if (habit != null) {
      say(tr(' Counts toward ', ' Suma a '));
      fact(habit.name, (c) => _habit(c, t), dot: habit.colorValue);
      say('.');
    }
    if (book != null) {
      say(tr(' From ', ' Es de '));
      fact(bookName(book), (c) => _book(c, t), icon: Ic.book2);
      say('.');
    }

    final adds = <(IconData, String, void Function(BuildContext))>[
      if (t.due != null && t.reminders.isEmpty) (Ic.bell, tr('Reminder', 'Aviso'), (c) => _bell(c, t, null)),
      (Ic.tag, tr('Tag', 'Etiqueta'), (c) => addTag(c, t)),
      if (!t.isNote && t.recurrence == null) (Ic.repeat, tr('Repeat', 'Repetir'), (c) => repeat(c, t)),
    ];
    final more = <(String, String, IconData, VoidCallback)>[
      if (!t.isNote && onSubtask != null) ('sub', tr('Subtask', 'Subtarea'), Ic.gitBranch, onSubtask!),
      if (onFile != null) ('file', tr('File', 'Archivo'), Ic.paperclip, onFile!),
      if (!t.isNote && onDependency != null) ('dep', tr('Waits for another task', 'Espera a otra tarea'), Ic.link, onDependency!),
      if (!t.isNote && t.start == null) ('start', tr('Start date', 'Fecha de inicio'), Ic.calendarPlus, () => _start(context, t)),
      if (!t.isNote && t.estimate == 0) ('est', tr('Estimate', 'Estimación'), Ic.hourglass, () => _estimate(context, t)),
      if (!t.isNote && habit == null && destOn(Dest.habits) && s.activeHabits.isNotEmpty) ('habit', tr('Habit', 'Hábito'), Ic.flame, () => _habit(context, t)),
      if (book == null && destOn(Dest.library) && Vault.instance.books.isNotEmpty) ('book', tr('Book', 'Libro'), Ic.book2, () => _book(context, t)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text.rich(TextSpan(children: out), style: TextStyle(fontSize: size, height: 1.6, fontWeight: FontWeight.w600, letterSpacing: -.2, color: C.faint)),
      const SizedBox(height: Sp.md),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final (icon, label, tap) in adds) Builder(builder: (c) => Pill(icon: icon, label: label, onTap: () => tap(c))),
        Builder(
          builder: (c) => Pill(
            icon: Ic.plus,
            label: tr('More', 'Más'),
            onTap: () async {
              final box = c.findRenderObject() as RenderBox;
              final r = await menuAt<String>(c, box.localToGlobal(Offset(0, box.size.height + 6)), [for (final (k, label, icon, _) in more) MenuOpt(k, label, icon: icon)], title: tr('Add to this task', 'Añadir a la tarea'));
              if (r != null && context.mounted) more.firstWhere((x) => x.$1 == r).$4();
            },
          ),
        ),
      ]),
    ]);
  }

  static Offset _under(BuildContext c) {
    final box = c.findRenderObject() as RenderBox?;
    return box == null ? TapOrigin.last ?? const Offset(200, 260) : box.localToGlobal(Offset(0, box.size.height + 4));
  }

  static Future<void> _stage(BuildContext c, Task t, int now) async {
    final r = await menuAt<int>(c, _under(c), [
      MenuOpt(0, tr('To do', 'Por hacer'), icon: Ic.circleDashed, selected: t.isOpen && now == 0),
      MenuOpt(1, tr('In progress', 'En curso'), icon: Ic.timer, selected: now == 1),
      MenuOpt(2, tr('Done', 'Hecha'), icon: Ic.circleCheck, selected: now == 2),
    ]);
    if (r == null || !c.mounted) return;
    if (r == 2) {
      if (t.isOpen) finishTask(c, t);
    } else if (r != now || !t.isOpen) {
      AppState.instance.setStage(t, r);
    }
  }

  static Future<void> _priority(BuildContext c, Task t) async {
    final p = await pickPriority(c, _under(c), t.priority);
    if (p != null) AppState.instance.update(t, (t) => t.priority = p);
  }

  static Future<void> _list(BuildContext c, Task t) async {
    final l = await pickList(c, current: t.listId);
    if (l == null) return;
    AppState.instance.update(t, (t) {
      t.listId = l.isEmpty ? null : l;
      t.sectionId = null;
    });
  }

  static Future<void> _section(BuildContext c, Task t, TaskList list) async {
    final r = await menuAt<String>(c, _under(c), [
      MenuOpt('', tr('No section', 'Sin sección'), selected: t.sectionId == null),
      for (final sec in list.sections) MenuOpt(sec.id, sec.name, selected: t.sectionId == sec.id),
    ]);
    if (r != null) AppState.instance.update(t, (t) => t.sectionId = r.isEmpty ? null : r);
  }

  static Future<void> _tag(BuildContext c, Task t, String tag) async {
    final r = await menuAt<String>(c, _under(c), [
      MenuOpt('see', tr('See all with this tag', 'Ver todas con esta etiqueta'), icon: Ic.list),
      MenuOpt('del', tr('Remove', 'Quitar'), icon: Ic.x, danger: true),
    ], title: '#$tag');
    if (r == 'see') Nav.instance.select(Sel.tag(tag));
    if (r == 'del') AppState.instance.update(t, (t) => t.tags = [...t.tags]..remove(tag));
  }

  static Future<void> addTag(BuildContext context, Task task) async {
    final s = AppState.instance;
    final c = TextEditingController();
    final tags = s.allTags.where((x) => !task.tags.contains(x)).toList();
    final r = await showSqDialog<String>(
      context,
      width: 420,
      scroll: true,
      builder: (ctx) => SqAlert(
        title: tr('Tag', 'Etiqueta'),
        actions: dialogActions(ctx, ok: tr('Add', 'Añadir'), onOk: () => Navigator.pop(ctx, c.text)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Field(controller: c, autofocus: true, hint: tr('name or parent/child', 'nombre o padre/hija'), icon: Ic.hash, onSubmit: (v) => Navigator.pop(ctx, v)),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: Sp.md),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final t in tags) Chip2('#$t', color: tagColor(t), raised: true, onTap: () => Navigator.pop(ctx, t))],
              ),
            ],
          ],
        ),
      ),
    );
    Future.delayed(Mo.slow + const Duration(milliseconds: 200), c.dispose);
    final v = r?.trim().replaceAll('#', '').replaceAll(' ', '-');
    if (v != null && v.isNotEmpty && !task.tags.contains(v)) s.update(task, (t) => t.tags = [...t.tags, v]);
  }

  static Future<void> repeat(BuildContext c, Task t) async {
    final r = await pickRecurrence(c, t.recurrence, t.due ?? DateTime.now());
    if (r == null) return;
    AppState.instance.update(t, (t) {
      t.recurrence = r.freq == null ? null : r.value;
      if (t.recurrence != null) t.due ??= dateOnly(DateTime.now());
    });
  }

  static Future<void> _bell(BuildContext c, Task t, int? old) async {
    final s = AppState.instance;
    if (old != null) {
      final r = await menuAt<String>(c, _under(c), [
        MenuOpt('edit', tr('Change', 'Cambiar'), icon: Ic.bell),
        MenuOpt('more', tr('Add another', 'Añadir otro'), icon: Ic.plus),
        MenuOpt('del', tr('Remove', 'Quitar'), icon: Ic.x, danger: true),
      ]);
      if (r == 'del') s.update(t, (t) => t.reminders = [...t.reminders]..remove(old), label: tr('Remove reminder', 'Quitar recordatorio'));
      if (r == null || r == 'del' || !c.mounted) return;
      if (r == 'more') old = null;
    }
    final m = await pickReminder(c, allDay: !t.hasTime);
    if (m == null || m < 0) return;
    s.update(t, (t) => t.reminders = ({...t.reminders.where((x) => x != old), m}.toList()..sort()), label: tr('Reminder', 'Recordatorio'));
  }

  static Future<void> _start(BuildContext c, Task t) async {
    final s = AppState.instance;
    if (t.start != null) {
      final r = await menuAt<String>(c, _under(c), [MenuOpt('edit', tr('Change start', 'Cambiar inicio'), icon: Ic.calendar), MenuOpt('clear', tr('Remove start', 'Quitar inicio'), icon: Ic.x, danger: true)]);
      if (r == 'clear') s.update(t, (t) => t.start = null);
      if (r != 'edit' || !c.mounted) return;
    }
    final d = await pickDateSq(context: c, title: tr('Starts on', 'Empieza el'), firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: t.start ?? t.due ?? DateTime.now());
    if (d == null) return;
    s.update(t, (t) {
      t.start = d;
      if (t.due != null && t.due!.isBefore(d)) t.due = d;
      t.due ??= d;
    }, label: tr('Start date', 'Fecha de inicio'));
  }

  static Future<void> _estimate(BuildContext c, Task t) async {
    final r = await menuAt<int>(c, _under(c), [
      for (var i = 0; i <= 8; i++) MenuOpt(i, i == 0 ? tr('No estimate', 'Sin estimación') : '${fmtLength(i * 25)} · $i ${i == 1 ? 'pomodoro' : 'pomodoros'}', selected: t.estimate == i),
    ], title: tr('How long will it take?', '¿Cuánto te llevará?'));
    if (r != null) AppState.instance.update(t, (t) => t.estimate = r);
  }

  static Future<void> _habit(BuildContext c, Task t) async {
    final s = AppState.instance;
    final r = await pickOneSq<String>(c, tr('Counts toward a habit when completed', 'Suma a un hábito al completarla'), [
      PickOpt('', tr('None', 'Ninguno'), icon: Ic.x, selected: t.habitId == null),
      for (final h in s.activeHabits) PickOpt(h.id, h.name, glyph: h.emoji.isNotEmpty ? h.emoji : null, icon: h.emoji.isEmpty ? Ic.flame : null, color: h.colorValue, selected: h.id == t.habitId),
    ]);
    if (r != null) s.update(t, (t) => t.habitId = r.isEmpty ? null : r, label: tr('Link habit', 'Enlazar hábito'));
  }

  static Future<void> _book(BuildContext c, Task t) async {
    final s = AppState.instance;
    final book = t.bookId == null ? null : Vault.instance.books[t.bookId];
    if (book != null) {
      final r = await pickOneSq<String>(c, bookName(book), [
        PickOpt('open', tr('Open it', 'Abrirlo'), icon: Ic.book2),
        PickOpt('other', tr('Choose another', 'Elegir otro'), icon: Ic.search),
        PickOpt('', tr('Unlink', 'Desenlazar'), icon: Ic.x),
      ]);
      if (!c.mounted || r == null) return;
      if (r == 'open') return openBook(book.id);
      if (r.isEmpty) return s.update(t, (t) => t.bookId = null, label: tr('Link book', 'Enlazar libro'));
    }
    final b = await pickBook(c);
    if (b != null) s.update(t, (t) => t.bookId = b.id, label: tr('Link book', 'Enlazar libro'));
  }
}

class _NoBaseline extends SingleChildRenderObjectWidget {
  const _NoBaseline({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNoBaseline();
}

class _RenderNoBaseline extends RenderProxyBox {
  @override
  double? computeDryBaseline(BoxConstraints constraints, TextBaseline baseline) => null;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) => null;
}

class _Fact extends StatelessWidget {
  const _Fact(this.text, this.tap, {this.icon, this.dot, required this.color, required this.size, this.tip, this.tail = ''});
  final String text;
  final void Function(BuildContext) tap;
  final IconData? icon;
  final Color? dot;
  final Color color;
  final double size;
  final String? tip;
  final String tail;

  @override
  Widget build(BuildContext context) {
    final line = size * 1.35;
    final body = Hover(
      onTap: () => tap(context),
      r: R.xs,
      hoverColor: Colors.transparent,
      builder: (h) => Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: -4,
          right: -4,
          top: -1,
          bottom: -1,
          child: _NoBaseline(
            child: AnimatedContainer(
              duration: Mo.fast,
              curve: Mo.ease,
              decoration: BoxDecoration(color: h ? C.active : Colors.transparent, borderRadius: BorderRadius.circular(R.xs)),
            ),
          ),
        ),
        Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (dot != null) SizedBox(width: 13, height: line, child: _NoBaseline(child: Align(alignment: Alignment.centerLeft, child: Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: dot))))),
          if (icon != null) SizedBox(width: 18, height: line, child: Align(alignment: Alignment.centerLeft, child: Icon(icon, size: 13, color: C.muted))),
          Flexible(
            child: Text(text,
                style: TextStyle(fontSize: size, height: 1.35, fontWeight: FontWeight.w600, letterSpacing: -.2, color: color, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ]),
      ]),
    );
    final Widget fact = tip == null ? body : Tooltip(message: tip!, child: body);
    return MediaQuery.withNoTextScaling(
      child: tail.isEmpty
          ? fact
          : Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Flexible(child: fact),
              Text(tail, style: TextStyle(fontSize: size, height: 1.35, fontWeight: FontWeight.w600, letterSpacing: -.2, color: C.faint)),
            ]),
    );
  }
}
