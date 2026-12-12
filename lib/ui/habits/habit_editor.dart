part of 'habits_view.dart';

final _templates = [
  (tr('Drink water', 'Beber agua'), 'drop', 0xFF3D8BFF, 8, 'vasos', false, 0),
  (tr('Read', 'Leer'), 'book', 0xFFFF9F0A, 20, 'min', false, 0),
  (tr('Meditate', 'Meditar'), 'leaf', 0xFF30D158, 10, 'min', false, 0),
  (tr('Exercise', 'Ejercicio'), 'barbell', 0xFFFF5A4E, 1, '', false, 3),
  (tr('Sleep 8 h', 'Dormir 8 h'), 'moon', 0xFF5E5CE6, 1, '', false, 0),
  (tr('Study', 'Estudiar'), 'student', 0xFFFFCF33, 60, 'min', false, 0),
  (tr('Walk', 'Caminar'), 'walk', 0xFF2ED3C6, 30, 'min', false, 0),
  (tr('Daily', 'Diario'), 'pen', 0xFFBF5AF2, 1, '', false, 0),
  (tr('No sugar', 'Sin azúcar'), 'apple', 0xFFFF5E8E, 1, '', true, 0),
  (tr('Less phone', 'Menos móvil'), 'phoneOff', 0xFFFF9F0A, 1, '', true, 0),
  (tr('Quit smoking', 'Dejar de fumar'), 'fire', 0xFFFF5A4E, 1, 'cigarros', true, 0),
];

final _units = [tr('times', 'veces'), tr('glasses', 'vasos'), 'min', tr('pages', 'páginas'), 'km', tr('steps', 'pasos')];

Future<void> editHabit(BuildContext context, Habit? h, {int? preset}) async {
  final s = AppState.instance;
  final name = TextEditingController(text: h?.name ?? '');
  final unit = TextEditingController(text: h?.unit ?? '');
  final why = TextEditingController(text: h?.why ?? '');
  final area = TextEditingController(text: h?.area ?? '');
  var emoji = h?.emoji ?? 'star';
  var color = h?.color ?? listColors[6];
  var quit = h?.quit ?? false;
  var goal = h?.goal ?? 1;
  var limit = h?.limit ?? 0;
  var days = [...?h?.weekdays];
  var part = h?.part ?? HabitPart.any;
  var freq = (h?.everyDays ?? 0) > 1 ? 'every' : ((h?.timesPerWeek ?? 0) > 0 ? 'times' : 'days');
  var times = (h?.timesPerWeek ?? 0) > 0 ? h!.timesPerWeek : 3;
  var every = (h?.everyDays ?? 0) > 1 ? h!.everyDays : 2;
  final reminders = <int>[...?h?.allReminders];
  DateTime? start = h?.start;
  DateTime? end = h?.end;
  var target = h?.targetDays ?? 0;
  var icons = false;
  if (h == null && preset != null) {
    final t = _templates[preset];
    name.text = t.$1;
    emoji = t.$2;
    color = t.$3;
    quit = t.$6;
    if (!quit) goal = t.$4;
    unit.text = t.$5;
    if (t.$7 > 0) {
      freq = 'times';
      times = t.$7;
    }
  }
  final areas = {for (final x in s.habits.values) if (x.area.isNotEmpty) x.area, tr('Health', 'Salud'), tr('Mind', 'Mente'), tr('Study', 'Estudio'), tr('Work', 'Trabajo')}.toList();

  String hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

  final r = await showSqDialog<String>(
    context,
    width: 580,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final c = Color(color);
      Widget label(String t, [String? sub]) => Padding(
            padding: const EdgeInsets.only(top: Sp.xl, bottom: Sp.sm),
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Flexible(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w600))),
              if (sub != null) ...[
                const SizedBox(width: Sp.sm),
                Expanded(child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.faint, fontSize: Fs.xs))),
              ],
            ]),
          );
      Widget chip(String t, bool on, VoidCallback onTap, {IconData? icon}) => Hover(
            onTap: onTap,
            r: 999,
            color: on ? c.withValues(alpha: .16) : C.s4,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            builder: (hv) => Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: on ? c : C.faint), const SizedBox(width: 6)],
              Text(t, style: TextStyle(color: on ? C.text : (hv ? C.text : C.muted), fontSize: Fs.sm, fontWeight: FontWeight.w400)),
            ]),
          );
      final date = DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code);

      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .86),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(h == null ? tr('New habit', 'Nuevo hábito') : tr('Edit habit', 'Editar hábito'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
                const SizedBox(height: Sp.lg),
                Row(children: [
                  Hover(
                    onTap: () => set(() => icons = !icons),
                    r: R.md,
                    color: c.withValues(alpha: .14),
                    builder: (_) => SizedBox(width: 44, height: 44, child: Center(child: Glyph(emoji, size: 20, color: c))),
                  ),
                  const SizedBox(width: Sp.md),
                  Expanded(child: Field(controller: name, hint: quit ? tr('What do you want to quit?', '¿Qué quieres dejar?') : tr('What do you want to do every day?', '¿Qué quieres hacer cada día?'), autofocus: h == null)),
                ]),
                AnimatedSize(
                  duration: Mo.base,
                  curve: Mo.ease,
                  child: icons
                      ? Padding(
                          padding: const EdgeInsets.only(top: Sp.md),
                          child: GlyphPicker(value: emoji, color: c, onChanged: (k) => set(() => emoji = k), keys: habitGlyphs),
                        )
                      : const SizedBox(width: double.infinity),
                ),
                const SizedBox(height: Sp.md),
                ColorDots(value: color, onChanged: (v) => set(() => color = v), size: 22),
                if (h == null) ...[
                  label(tr('Start from a template', 'Empieza con una plantilla')),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final t in _templates)
                      chip(t.$1, name.text == t.$1, () => set(() {
                            name.text = t.$1;
                            emoji = t.$2;
                            color = t.$3;
                            quit = t.$6;
                            if (t.$6) {
                              limit = 0;
                              unit.text = t.$5;
                            } else {
                              goal = t.$4;
                              unit.text = t.$5;
                            }
                            if (t.$7 > 0) {
                              freq = 'times';
                              times = t.$7;
                            } else {
                              freq = 'days';
                              days = [];
                            }
                          }), icon: glyphs[t.$2]),
                  ]),
                ],
                label(tr('Type', 'Tipo')),
                SegTabs<bool>(
                  items: [(false, tr('Build a habit', 'Crear un hábito'), Ic.plus), (true, tr('Break a habit', 'Dejar un hábito'), Ic.ban)],
                  value: quit,
                  onChanged: (v) => set(() => quit = v),
                ),
                if (quit)
                  Padding(
                    padding: EdgeInsets.only(top: Sp.sm),
                    child: Text(tr('Every clean day adds to your streak. If you slip, log it with one tap: that way you see the truth and how far you\'ve come.', 'Cada día limpio suma a la racha. Si recaes, apúntalo con un toque: así ves la verdad y cuánto llevas.'),
                        style: TextStyle(color: C.faint, fontSize: Fs.xs, height: 1.45)),
                  ),
                label(tr('Frequency', 'Frecuencia')),
                SegTabs<String>(
                  items: [('days', tr('Days', 'Días'), null), ('times', tr('Times per week', 'Veces por semana'), null), ('every', tr('Every X days', 'Cada X días'), null)],
                  value: freq,
                  onChanged: (v) => set(() => freq = v),
                ),
                const SizedBox(height: Sp.md),
                if (freq == 'days')
                  Row(children: [
                    for (var d = 1; d <= 7; d++) ...[
                      if (d > 1) const SizedBox(width: 6),
                      Expanded(
                        child: Hover(
                          onTap: () => set(() => days.contains(d) ? days.remove(d) : days.add(d)),
                          r: R.sm,
                          color: days.isEmpty || days.contains(d) ? c.withValues(alpha: .18) : C.s4,
                          builder: (_) => SizedBox(
                            height: 36,
                            child: Center(
                              child: Text(weekdayShort[d - 1],
                                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: Fs.sm, color: days.isEmpty || days.contains(d) ? C.text : C.faint)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ]),
                if (freq == 'days')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(days.isEmpty || days.length == 7 ? tr('Every day', 'Todos los días') : tr('${days.length} days a week. On the others you rest without breaking the streak.', '${days.length} días a la semana. Los demás descansas sin romper la racha.'),
                        style: const TextStyle(color: C.faint, fontSize: Fs.xs)),
                  ),
                if (freq == 'times') _Num(label: tr('times a week', 'veces a la semana'), value: times, min: 1, max: 7, onChanged: (v) => set(() => times = v)),
                if (freq == 'every') _Num(label: every == 1 ? tr('day', 'día') : tr('days between one time and the next', 'días entre una vez y la siguiente'), value: every, min: 2, max: 60, onChanged: (v) => set(() => every = v)),
                label(quit ? tr('Limit', 'Límite') : tr('Daily goal', 'Objetivo diario'), quit ? tr('0 = none all day', '0 = nada en todo el día') : null),
                Row(children: [
                  Expanded(
                    child: quit
                        ? _Num(label: tr('at most per day', 'como mucho al día'), value: limit, min: 0, max: 99, onChanged: (v) => set(() => limit = v))
                        : _Num(label: '', value: goal, min: 1, max: 99999, step: goal >= 100 ? 50 : (goal >= 20 ? 5 : 1), onChanged: (v) => set(() => goal = v)),
                  ),
                  const SizedBox(width: Sp.md),
                  Flexible(child: SizedBox(width: 150, child: Field(controller: unit, hint: tr('Unit', 'Unidad'), dense: true))),
                ]),
                const SizedBox(height: Sp.sm),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final u in _units) chip(u, unit.text == u, () => set(() => unit.text = unit.text == u ? '' : u)),
                ]),
                label(tr('Time of day', 'Momento del día'), tr('to sort the list', 'para ordenar la lista')),
                SegTabs<HabitPart>(
                  dense: true,
                  items: [for (final p in HabitPart.values) (p, _partNames[p]!, null)],
                  value: part,
                  onChanged: (v) => set(() => part = v),
                ),
                label(tr('Reminders', 'Avisos'), reminders.isEmpty ? tr('no reminder', 'sin aviso') : null),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in reminders)
                    Container(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      height: 32,
                      decoration: sqBox(color: C.s4, r: 999, border: C.lineSoft),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Ic.bell, size: 13, color: C.faint),
                        const SizedBox(width: 6),
                        Text(hm(m), style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w400, fontFeatures: [FontFeature.tabularFigures()])),
                        IconBtn(Ic.x, size: 24, iconSize: 12, tip: tr('Remove', 'Quitar'), onTap: () => set(() => reminders.remove(m))),
                      ]),
                    ),
                  chip(tr('Add reminder', 'Añadir aviso'), false, () async {
                    final t = await pickTimeSq(context: ctx, initialTime: TimeOfDay(hour: reminders.isEmpty ? 9 : (reminders.last ~/ 60 + 3) % 24, minute: 0));
                    if (t != null) set(() => reminders..add(t.hour * 60 + t.minute)..sort());
                  }, icon: Ic.plus),
                ]),
                label(tr('Why', 'Por qué'), tr('you\'ll see it when it gets hard', 'lo verás cuando cueste')),
                Field(controller: why, hint: quit ? tr('E.g. I want to sleep better and save money', 'Ej.: quiero dormir mejor y ahorrar') : tr('E.g. I want more energy', 'Ej.: quiero tener más energía'), maxLines: 2),
                label(tr('Area', 'Área')),
                Row(children: [
                  Flexible(child: SizedBox(width: 180, child: Field(controller: area, hint: tr('Health, Study…', 'Salud, Estudio…'), dense: true))),
                  const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final a in areas.take(5)) chip(a, area.text == a, () => set(() => area.text = area.text == a ? '' : a)),
                    ]),
                  ),
                ]),
                label(tr('Dates and goal', 'Fechas y meta')),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  chip(start == null ? tr('Starts today', 'Empieza hoy') : tr('Starts on ${date.format(start!)}', 'Empieza el ${date.format(start!)}'), start != null, () async {
                    final d = await pickDateSq(context: ctx, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: start ?? DateTime.now());
                    if (d != null) set(() => start = d);
                  }, icon: Ic.calendarPlus),
                  chip(end == null ? tr('No end', 'Sin fin') : tr('Ends on ${date.format(end!)}', 'Termina el ${date.format(end!)}'), end != null, () async {
                    final d = await pickDateSq(context: ctx, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: end ?? addDays(DateTime.now(), 30));
                    if (d != null) set(() => end = d);
                  }, icon: Ic.calendarX),
                ]),
                const SizedBox(height: Sp.sm),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final n in [0, 7, 21, 30, 66, 100, 365]) chip(n == 0 ? tr('No goal', 'Sin meta') : tr('$n days', '$n días'), target == n, () => set(() => target = n), icon: n == 0 ? null : Ic.target),
                ]),
                const SizedBox(height: Sp.xl),
              ]),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.md, Sp.xl, Sp.xl),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: C.lineSoft))),
            child: MediaQuery.sizeOf(ctx).width < 600
                ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (h != null) ...[
                      Row(children: [
                        Btn(tr('Delete', 'Borrar'), danger: true, ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'delete')),
                        Btn(h.archived ? tr('Restore', 'Recuperar') : tr('Archive', 'Archivar'), ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'archive')),
                      ]),
                      const SizedBox(height: Sp.sm),
                    ],
                    dialogActions(ctx, ok: h == null ? tr('Create habit', 'Crear hábito') : tr('Save', 'Guardar'), onOk: () => Navigator.pop(ctx, 'ok')),
                  ])
                : Row(children: [
              if (h != null) ...[
                Btn(tr('Delete', 'Borrar'), danger: true, ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'delete')),
                Btn(h.archived ? tr('Restore', 'Recuperar') : tr('Archive', 'Archivar'), ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'archive')),
              ],
              const Spacer(),
              SizedBox(width: 130, child: Btn(tr('Cancel', 'Cancelar'), pill: true, onTap: () => Navigator.pop(ctx))),
              const SizedBox(width: Sp.sm),
              SizedBox(width: 150, child: Btn(h == null ? tr('Create habit', 'Crear hábito') : tr('Save', 'Guardar'), pill: true, primary: true, onTap: () => Navigator.pop(ctx, 'ok'))),
            ]),
          ),
        ]),
      );
    }),
  );
  if (!context.mounted) return;
  if (r == 'ok' && name.text.trim().isNotEmpty) {
    final now = DateTime.now();
    final x = h ?? Habit(id: newId(), name: '', createdAt: now, order: s.habits.length.toDouble());
    x
      ..name = name.text.trim()
      ..emoji = emoji
      ..color = color
      ..quit = quit
      ..limit = limit
      ..unit = unit.text.trim()
      ..why = why.text.trim()
      ..area = area.text.trim()
      ..weekdays = freq == 'days' && days.length < 7 ? days : []
      ..timesPerWeek = freq == 'times' ? times : 0
      ..everyDays = freq == 'every' ? every : 0
      ..reminder = reminders.isEmpty ? null : reminders.first
      ..reminders = reminders.length > 1 ? reminders.sublist(1) : []
      ..start = start
      ..end = end
      ..targetDays = target
      ..part = part;
    if (h == null) {
      x.goal = quit ? 1 : goal;
    } else if (!quit) {
      x.setGoal(goal, now);
    }
    s.saveHabit(x);
  } else if (r == 'delete' && h != null) {
    s.deleteHabit(h);
    HabitNav.open.value = null;
    toast(context, tr('Habit deleted', 'Hábito borrado'), undo: true);
  } else if (r == 'archive' && h != null) {
    s.saveHabit(h..archived = !h.archived, label: h.archived ? tr('Archive habit', 'Archivar hábito') : tr('Restore habit', 'Recuperar hábito'));
    HabitNav.open.value = null;
  }
  Future.delayed(const Duration(milliseconds: 600), () {
    for (final c in [name, unit, why, area]) {
      c.dispose();
    }
  });
}

class _Num extends StatelessWidget {
  const _Num({required this.label, required this.value, required this.min, required this.max, required this.onChanged, this.step = 1});
  final String label;
  final int value, min, max, step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          constraints: const BoxConstraints(minHeight: 36),
          decoration: sqBox(color: C.s4, r: R.sm, border: C.lineSoft),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            IconBtn(Ic.minus, size: 34, iconSize: 14, tip: tr('Less', 'Menos'), onTap: value - step >= min ? () => onChanged(value - step) : (value > min ? () => onChanged(min) : null)),
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? 44 : 56,
              child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(color: C.text, fontSize: Fs.md, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            IconBtn(Ic.plus, size: 34, iconSize: 14, tip: tr('More', 'Más'), onTap: value + step <= max ? () => onChanged(value + step) : null),
          ]),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(width: Sp.md),
          Expanded(child: Text(label, style: const TextStyle(color: C.muted, fontSize: Fs.sm))),
        ],
      ]);
}
