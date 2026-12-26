part of 'study_view.dart';

class _SubjectWeek extends StatefulWidget {
  const _SubjectWeek({required this.p, required this.color});
  final _SubjectPageState p;
  final Color color;

  @override
  State<_SubjectWeek> createState() => _SubjectWeekState();
}

class _SubjectWeekState extends State<_SubjectWeek> {
  DateTime? _day;
  final _task = TextEditingController();

  _SubjectPageState get p => widget.p;
  Subject get s => p.s;

  @override
  void dispose() {
    _task.dispose();
    super.dispose();
  }

  List<StudySlot> _slots(DateTime d) => [for (final x in s.slots) if (x.day == d.weekday) x]..sort((a, b) => a.start.compareTo(b.start));
  List<Exam> _exams(DateTime d) => [for (final e in s.exams) if (dateOnly(e.date) == d) e];
  List<Task> _tasks(DateTime d) => [for (final t in _tasksOf(s)) if (t.due != null && dateOnly(t.due!) == d && (t.shownOpen || t.isDone)) t]..sort((a, b) => a.isOpen == b.isOpen ? a.due!.compareTo(b.due!) : (a.isOpen ? -1 : 1));
  List<_Thing> _added(DateTime d) => [for (final i in s.items) if (dateOnly(i.added) == d) _Thing(i)];

  String _long(DateTime d) => toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(d));
  String _name(DateTime d) => DateFormat('EEEE', Lang.code).format(d);

  void _addTask(String text) {
    if (text.trim().isEmpty || _day == null) return;
    _newTask(s, text, day: _day);
    haptic();
    _task.clear();
  }

  Future<void> _addClass() async {
    final d = _day!, same = _slots(d);
    final from = same.isEmpty ? (s.slots.firstOrNull?.start ?? 540) : same.last.end, long = s.slots.isEmpty ? 60 : s.slots.first.end - s.slots.first.start;
    final at = await pickTimeSq(context: context, initialTime: TimeOfDay(hour: (from ~/ 60) % 24, minute: from % 60), title: tr('Class every ${_name(d)}, from', 'Clase cada ${_name(d)}, desde'));
    if (at == null || !mounted) return;
    final start = at.hour * 60 + at.minute, slot = StudySlot(d.weekday, start, min(start + long, 1439));
    s.slots.add(slot);
    p._save();
    toast(context, tr('Class every ${_name(d)}, ${_clock(slot.start)} – ${_clock(slot.end)}', 'Clase cada ${_name(d)}, ${_clock(slot.start)} – ${_clock(slot.end)}'), onUndo: () {
      s.slots.remove(slot);
      Vault.instance.saveSubject(s);
    });
  }

  Future<void> _classMenu(StudySlot x, Offset at) async {
    final r = await menuAt<String>(context, at, [
      MenuOpt('from', tr('Change when it starts', 'Cambiar cuándo empieza'), icon: Ic.clock),
      MenuOpt('to', tr('Change when it ends', 'Cambiar cuándo acaba'), icon: Ic.clock),
      MenuOpt('delete', tr('Remove class', 'Quitar clase'), icon: Ic.trash2, danger: true, divider: true),
    ]);
    if (!mounted || r == null) return;
    if (r == 'delete') {
      s.slots.remove(x);
      p._save();
      return toast(context, tr('Class removed', 'Clase quitada'), onUndo: () {
        s.slots.add(x);
        Vault.instance.saveSubject(s);
      });
    }
    final m = r == 'from' ? x.start : x.end;
    final to = await pickTimeSq(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (to == null) return;
    final v = to.hour * 60 + to.minute, long = x.end - x.start;
    if (r == 'from') {
      x.start = v;
      x.end = min(v + long, 1439);
    } else {
      x.end = max(v, x.start + 5);
    }
    p._save();
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now()), first = weekStartOf(today);
    return LayoutBuilder(builder: (context, box) {
      final phone = box.maxWidth < 600, pad = _listPad(context);
      return _Box(
        padding: EdgeInsets.all(pad),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var d = 0; d < 7; d++) ...[
                if (d > 0) const SizedBox(width: Sp.xs),
                Expanded(child: _cell(addDays(first, d), today, phone, _rowR(context))),
              ],
            ]),
          ),
          AnimatedSize(
            duration: reduceMotion ? Duration.zero : Mo.panel,
            curve: Mo.settle,
            alignment: Alignment.topCenter,
            child: _day == null ? const SizedBox(width: double.infinity) : _open(_day!, phone),
          ),
        ]),
      );
    });
  }

  Widget _cell(DateTime date, DateTime today, bool phone, double r) {
    final c = widget.color, d = date.weekday, isToday = date == today, picked = date == _day;
    final slots = _slots(date), exams = _exams(date), tasks = _tasks(date).where((t) => t.isOpen).length, added = _added(date).length;
    final mins = s.log[dayKey(date)] ?? 0, dots = (mins / 10).ceil();
    const fig = [FontFeature.tabularFigures()];
    final tip = [if (mins > 0) studyTime(mins), for (final x in slots) '${_clock(x.start)} – ${_clock(x.end)}', for (final e in exams) e.title, if (added > 0) tr('$added added', added == 1 ? '1 cosa añadida' : '$added cosas añadidas')].join(' · ');
    return Tooltip(
      message: tip.isEmpty ? tr('See or add something', 'Ver o añadir algo') : tip,
      waitDuration: const Duration(milliseconds: 400),
      child: Semantics(
        button: true,
        selected: picked,
        label: _long(date),
        child: Hover(
          key: ValueKey('day-$d'),
          onTap: () {
            haptic();
            _task.clear();
            setState(() => _day = picked ? null : date);
          },
          r: r,
          color: picked ? _tint(c, .26, _paper) : (isToday ? _tint(c, .12, _paper) : Colors.transparent),
          padding: EdgeInsets.symmetric(horizontal: phone ? Sp.xs : Sp.lg, vertical: phone ? Sp.sm : Sp.md),
          builder: (_) => Column(crossAxisAlignment: phone ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: phone ? weekdayShort[d - 1] : _days[d - 1]),
                  TextSpan(text: phone ? '\n${date.day}' : '  ${date.day}', style: TextStyle(color: isToday || picked ? C.text : C.dim)),
                ]),
                textAlign: phone ? TextAlign.center : TextAlign.start,
                style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w700, color: isToday || picked ? C.text : C.faint, fontFeatures: fig),
              ),
            ),
            const SizedBox(height: Sp.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 26),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final e in exams) _tag(Exam.label(e.kind), C.text, C.onPrimary, phone),
                for (final x in slots) _tag(_clock(x.start), Color.alphaBlend(c.withValues(alpha: .26), C.s4), C.text, phone),
                if (tasks > 0) _tag(phone ? '$tasks' : (tasks == 1 ? tr('1 task', '1 tarea') : tr('$tasks tasks', '$tasks tareas')), C.fill, C.text2, phone),
                if (added > 0) _tag(phone ? '+$added' : tr('$added added', added == 1 ? '1 añadido' : '$added añadidos'), Colors.transparent, C.faint, phone),
              ]),
            ),
            const SizedBox(height: Sp.md),
            const Spacer(),
            SizedBox(
              height: 24,
              child: Align(
                alignment: phone ? Alignment.bottomCenter : Alignment.bottomLeft,
                child: Wrap(spacing: phone ? 3 : 4, runSpacing: phone ? 3 : 4, alignment: phone ? WrapAlignment.center : WrapAlignment.start, children: [
                  for (var i = 0; i < min(phone ? 8 : 14, max(1, dots)); i++) Container(width: phone ? 5 : 6, height: phone ? 5 : 6, decoration: BoxDecoration(color: i < dots ? dotInk(c) : C.active, shape: BoxShape.circle)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _tag(String t, Color bg, Color fg, bool phone) => Container(
        margin: const EdgeInsets.only(bottom: 4),
        height: 22,
        alignment: phone ? Alignment.center : Alignment.centerLeft,
        padding: EdgeInsets.symmetric(horizontal: phone ? 2 : Sp.sm),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(R.xs)),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(t, maxLines: 1, style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w700, color: fg, fontFeatures: const [FontFeature.tabularFigures()]))),
      );

  Widget _open(DateTime day, bool phone) {
    final slots = _slots(day), exams = _exams(day), tasks = _tasks(day), added = _added(day);
    final mins = s.log[dayKey(day)] ?? 0, pad = _rowPad(context);
    final bare = slots.isEmpty && exams.isEmpty && tasks.isEmpty && added.isEmpty;
    Widget line(IconData icon, String title, String sub, {VoidCallback? onTap, Widget? trailing}) => _Line(
          onTap: onTap,
          builder: (_) => Row(children: [
            SizedBox(width: 24, height: 32, child: Icon(icon, size: 18, color: _label(widget.color, .25))),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Text.rich(
                TextSpan(text: title, children: [if (sub.isNotEmpty) TextSpan(text: '  $sub', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.faint))]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w600, color: C.text, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
            ?trailing,
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad, Sp.lg, Sp.xs, Sp.xs),
        child: Row(children: [
          Expanded(
            child: Text.rich(
              TextSpan(text: _long(day), children: [if (mins > 0) TextSpan(text: '  ${studyTime(mins)}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint))]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: Fs.lg, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -.2, color: C.text),
            ),
          ),
          IconBtn(Ic.close, iconSize: 15, tip: tr('Close', 'Cerrar'), onTap: () => setState(() => _day = null)),
        ]),
      ),
      if (bare) Padding(padding: EdgeInsets.fromLTRB(pad, 0, pad, Sp.xs), child: Text(tr('Nothing yet for this day.', 'Aún no hay nada este día.'), style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.faint))),
      for (final x in slots)
        line(Ic.clock, tr('Class', 'Clase'), ['${_clock(x.start)} – ${_clock(x.end)}', if (s.room.isNotEmpty) s.room].join(' · '), trailing: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: touchUI(context) ? 40 : 28, iconSize: 16, tip: tr('Options', 'Opciones'), onTap: () => _classMenu(x, p._below(b))))),
      for (final e in exams) line(Ic.exam, e.title, Exam.label(e.kind), onTap: () => _editExam(context, s, e: e)),
      for (final x in added) line(x.icon, x.title, x.sub, onTap: () => p._openItem(x.item!)),
      for (final t in tasks) TaskTile(key: ValueKey(t.id), task: t, dense: true, showDate: false, showList: false, hideTag: _slug(s)),
      Padding(
        padding: EdgeInsets.fromLTRB(pad, Sp.sm, pad, pad),
        child: Builder(builder: (context) {
          final field = Field(controller: _task, dense: true, icon: Ic.plus, hint: tr('A task for ${_name(day)}', 'Una tarea para el ${_name(day)}'), onSubmit: _addTask);
          final btns = [
            Btn(tr('Note', 'Apunte'), icon: Ic.squarePen, pill: true, onTap: () => p.writeNote(day: day)),
            Btn(tr('Class', 'Clase'), icon: Ic.clock, pill: true, onTap: _addClass),
            Btn(tr('Exam', 'Examen'), icon: Ic.exam, pill: true, onTap: () => _editExam(context, s, day: day)),
          ];
          return phone
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [field, const SizedBox(height: Sp.sm), Row(children: [for (final (i, b) in btns.indexed) ...[if (i > 0) const SizedBox(width: Sp.xs), Expanded(child: b)]])])
              : Row(children: [Expanded(child: field), for (final b in btns) ...[const SizedBox(width: Sp.sm), b]]);
        }),
      ),
    ]);
  }
}
