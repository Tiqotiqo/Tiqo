import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../app/nav.dart';
import '../../app/tokens.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart' show fmtTime;
import '../kit.dart' show Hover;

/// La frase de hoy, calculada sola. Para pantallas que no tienen ya las listas del día.
class TodaySentence extends StatelessWidget {
  const TodaySentence({super.key, this.greet = true});
  final bool greet;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final all = s.tasks.values.where((t) => t.deletedAt == null && !t.isNote && !t.template && (t.parentId == null || !s.tasks.containsKey(t.parentId)));
    final day = all.where((t) => t.due != null && dateOnly(t.due!) == today).toList();
    final overdue = all.where((t) => t.shownOpen && (t.isOverdue(now) || !t.isOpen && dateOnly(t.due!).isBefore(today)) && dateOnly(t.due!) != today).toList();
    final habits = destOn(Dest.habits) ? s.habits.values.where((h) => !h.archived && h.scheduledOn(today)).toList() : <Habit>[];
    return DaySentence(
      greet: greet,
      day: today,
      today: today,
      now: now,
      label: tr('Today', 'Hoy'),
      open: day.where((t) => t.shownOpen).toList(),
      done: day.where((t) => !t.shownOpen).length,
      overdue: overdue,
      habits: habits,
      habitsDone: habits.where((h) => h.doneOn(today)).length,
      onOverdue: () => Nav.instance.select(const Sel.smart(SmartList.all)),
      onHabits: () => Nav.instance.go(Dest.habits),
    );
  }
}

/// El día contado en una frase (diseño.md 1.37): relleno en gris, datos en blanco con su icono.
class DaySentence extends StatelessWidget {
  const DaySentence({
    super.key,
    this.greet = true,
    this.focus = 0,
    required this.day,
    required this.today,
    required this.now,
    required this.label,
    required this.open,
    required this.done,
    required this.overdue,
    required this.habits,
    required this.habitsDone,
    required this.onOverdue,
    required this.onHabits,
  });
  final DateTime day;
  final DateTime today;
  final DateTime now;
  final String label;
  final List<Task> open;
  final int done;
  final List<Task> overdue;
  final List<Habit> habits;
  final int habitsDone;
  final VoidCallback onOverdue;
  final VoidCallback onHabits;
  final bool greet;

  /// Minutos de foco de ese día; se dicen solo si hay alguno.
  final int focus;

  static const _grey = TextStyle(color: C.faint, fontWeight: FontWeight.w600);
  static const _white = TextStyle(color: C.text, fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.3, height: 1.2);

  String _hm(DateTime d) => fmtTime(d);

  String get _hello {
    final h = now.hour;
    if (h >= 6 && h < 13) return tr('Good morning.', 'Buenos días.');
    if (h >= 13 && h < 21) return tr('Good afternoon.', 'Buenas tardes.');
    return tr('Good evening.', 'Buenas noches.');
  }

  @override
  Widget build(BuildContext context) {
    final isToday = day == today;
    final past = day.isBefore(today);
    final n = open.length;
    final hLeft = habits.length - habitsDone;
    final spans = <InlineSpan>[];
    void grey(String t) => spans.add(TextSpan(text: t, style: _grey));
    var order = 0;
    void chip(IconData icon, String t, {Color tint = C.text2, VoidCallback? onTap}) => spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SentenceFact(icon: icon, text: t, tint: tint, onTap: onTap, order: order++),
        ));
    String and(int i, int len) => i == 0 ? '' : (i == len - 1 ? tr(' and ', ' y ') : ', ');

    if (isToday && greet) grey('$_hello ');
    final facts = <void Function()>[
      if (n > 0) () => chip(Ic.circleCheck, Lang.es ? '$n ${n == 1 ? 'tarea' : 'tareas'}' : '$n ${n == 1 ? 'task' : 'tasks'}'),
      if (hLeft > 0) () => chip(Ic.flame, Lang.es ? '$hLeft ${hLeft == 1 ? 'hábito' : 'hábitos'}' : '$hLeft ${hLeft == 1 ? 'habit' : 'habits'}', onTap: onHabits),
    ];
    if (facts.isEmpty) {
      if (past) {
        grey(done > 0 ? tr('You got through ', 'Ese día cerraste ') : tr('Nothing was planned that day.', 'Ese día no había nada apuntado.'));
        if (done > 0) {
          chip(Ic.circleCheck, Lang.es ? '$done ${done == 1 ? 'tarea' : 'tareas'}' : '$done ${done == 1 ? 'task' : 'tasks'}');
          grey('.');
        }
      } else if (done > 0 || habitsDone > 0) {
        grey(isToday ? tr('Everything is done. Enjoy the rest of the day.', 'Lo tienes todo hecho. Disfruta del resto del día.') : tr('Everything is done for that day.', 'Ese día ya está hecho.'));
      } else {
        grey(isToday ? tr('Your day is clear. Jot something down with + or take a break.', 'Tienes el día libre. Apunta algo con + o descansa.') : tr('Nothing planned yet. Tap + to add something.', 'Aún no hay nada. Toca + para apuntar algo.'));
      }
    } else {
      final weekday = DateFormat('EEEE', Lang.code).format(day);
      final when = label.toLowerCase() == weekday.toLowerCase() ? tr('On $weekday', 'El $weekday') : label;
      grey(isToday ? tr('You have ', 'Tienes ') : (past ? tr('$when you had ', '$when tenías ') : tr('$when you have ', '$when tienes ')));
      for (final (i, f) in facts.indexed) {
        grey(and(i, facts.length));
        f();
      }
      grey('. ');
      final timed = open.where((t) => t.hasTime && t.due != null).toList()..sort((a, b) => a.due!.compareTo(b.due!));
      final next = isToday ? timed.where((t) => t.due!.isAfter(now)).firstOrNull : timed.firstOrNull;
      if (next != null) {
        grey(tr('Next up at ', 'Lo siguiente, a las '));
        chip(Ic.clock, _hm(next.due!));
        grey('. ');
        final end = timed.map((t) => t.due!.add(Duration(minutes: t.duration ?? 60))).reduce((a, b) => a.isAfter(b) ? a : b);
        if (dateOnly(end) == day && end.hour < 22) grey(tr('Free from ${_hm(end)}.', 'Libre a partir de las ${_hm(end)}.'));
      } else if (done > 0 && !past) {
        grey(tr('$done already done.', 'Ya llevas $done.'));
      }
    }
    if (focus > 0 && !day.isAfter(today)) {
      final f = focus < 60 ? '$focus min' : (focus % 60 == 0 ? '${focus ~/ 60} h' : '${focus ~/ 60} h ${focus % 60} min');
      grey(tr(' Focused for ', past ? ' Hiciste ' : ' Llevas '));
      chip(Ic.timer, f, onTap: () => Nav.instance.go(Dest.focus));
      grey(tr('.', ' de foco.'));
    }
    if (overdue.isNotEmpty) {
      final o = overdue.length;
      grey(tr(' Plus ', ' Arrastras '));
      chip(Ic.clockAlert, Lang.es ? '$o ${o == 1 ? 'vencida' : 'vencidas'}' : '$o overdue', tint: C.late, onTap: onOverdue);
      grey(tr(' from before.', '.'));
    }

    return SentenceText(spans);
  }
}

/// Una frase con datos dentro: relleno en gris y datos en blanco con su icono.
class SentenceText extends StatelessWidget {
  const SentenceText(this.spans, {super.key});
  final List<InlineSpan> spans;

  static const grey = DaySentence._grey;

  /// El signo que sigue a un dato va dentro de él: suelto, podía caer solo en la línea de abajo.
  List<InlineSpan> get _glued {
    final out = <InlineSpan>[];
    for (final x in spans) {
      final t = x is TextSpan ? x.text ?? '' : '';
      final last = out.lastOrNull;
      if (t.isNotEmpty && '.,;:'.contains(t[0]) && last is WidgetSpan && last.child is SentenceFact) {
        final f = last.child as SentenceFact;
        out.last = WidgetSpan(alignment: last.alignment, child: SentenceFact(key: f.key, icon: f.icon, text: f.text, tint: f.tint, onTap: f.onTap, order: f.order, on: f.on, tail: t[0]));
        if (t.length > 1) out.add(TextSpan(text: t.substring(1), style: x.style));
      } else {
        out.add(x);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: _glued),
        style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, height: 1.45, letterSpacing: -.3),
      );
}

/// Un dato dentro de una frase: icono en su cuadradito y el texto en blanco.
///
/// Al aparecer, los datos entran uno tras otro según [order]: el icono salta con un
/// muelle y la cifra del principio cuenta desde cero.
class SentenceFact extends StatefulWidget {
  const SentenceFact({super.key, required this.icon, required this.text, required this.tint, this.onTap, this.order = 0, this.on = false, this.tail = ''});
  final IconData icon;
  final String tail;
  final String text;
  final Color tint;

  /// Elegido: el dato filtra lo de debajo.
  final bool on;
  final VoidCallback? onTap;
  final int order;

  @override
  State<SentenceFact> createState() => _SentenceFactState();
}

class _SentenceFactState extends State<SentenceFact> with SingleTickerProviderStateMixin {
  static const _wait = Duration(milliseconds: 120);
  static const _step = Duration(milliseconds: 90);
  static const _run = Duration(milliseconds: 620);

  late final AnimationController _c;
  late final Animation<double> _pop;
  late final Animation<double> _count;
  late final Animation<double> _show;

  @override
  void initState() {
    super.initState();
    final wait = _wait + _step * widget.order;
    final total = wait + _run;
    final from = wait.inMilliseconds / total.inMilliseconds;
    _c = AnimationController(vsync: this, duration: total);
    _pop = CurvedAnimation(parent: _c, curve: Interval(from, 1, curve: Mo.pop));
    _count = CurvedAnimation(parent: _c, curve: Interval(from, 1, curve: Mo.enter));
    _show = CurvedAnimation(parent: _c, curve: Interval(from, from + (1 - from) * .4, curve: Mo.enter));
    if (AppState.instance.reduceMotion) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static final _lead = RegExp(r'^(\d+)(.*)$', dotAll: true);

  @override
  Widget build(BuildContext context) {
    final m = _lead.firstMatch(widget.text);
    final body = AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final text = m == null || _c.isCompleted ? widget.text : '${(int.parse(m.group(1)!) * _count.value).round()}${m.group(2)}';
        return Opacity(
          opacity: _show.value.clamp(0, 1),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Transform.scale(
              scale: .4 + .6 * _pop.value,
              child: Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(right: 5),
                decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.xs)),
                child: Icon(widget.icon, size: 14, color: widget.tint),
              ),
            ),
            Flexible(child: Text(text, style: DaySentence._white.copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
          ]),
        );
      },
    );
    final tail = widget.tail.isEmpty ? null : Text(widget.tail, style: DaySentence._white.copyWith(color: C.faint));
    Widget glue(Widget w) => tail == null ? w : Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: w), tail]);
    if (widget.onTap == null) return glue(body);
    return glue(Hover(
      onTap: widget.onTap,
      r: R.sm + 2,
      scale: .97,
      color: Colors.transparent,
      hoverColor: Colors.transparent,
      // La placa sale por fuera del dato: así la coma de después queda pegada a la palabra.
      builder: (h) => Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: -3,
          right: -5,
          top: -3,
          bottom: -3,
          child: AnimatedContainer(
            duration: Mo.fast,
            curve: Mo.ease,
            decoration: BoxDecoration(color: widget.on ? C.picked : (h ? C.hover : Colors.transparent), borderRadius: BorderRadius.circular(R.xs + 3)),
          ),
        ),
        body,
      ]),
    ));
  }
}
