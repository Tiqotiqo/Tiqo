part of 'habits_view.dart';

const _templates = [
  ('Beber agua', 'drop', 0xFF70A6F5, 8, 'vasos', false, 0),
  ('Leer', 'book', 0xFFA0ACBE, 20, 'min', false, 0),
  ('Meditar', 'leaf', 0xFF62C37A, 10, 'min', false, 0),
  ('Ejercicio', 'barbell', 0xFFED756E, 1, '', false, 3),
  ('Dormir 8 h', 'moon', 0xFF70A6F5, 1, '', false, 0),
  ('Estudiar', 'student', 0xFFEBBD57, 60, 'min', false, 0),
  ('Caminar', 'walk', 0xFF49C7C0, 30, 'min', false, 0),
  ('Diario', 'pen', 0xFFA0ACBE, 1, '', false, 0),
  ('Sin azúcar', 'apple', 0xFFE68AAF, 1, '', true, 0),
  ('Menos móvil', 'phoneOff', 0xFFF1944F, 1, '', true, 0),
  ('Dejar de fumar', 'fire', 0xFFED756E, 1, 'cigarros', true, 0),
];

const _units = ['veces', 'vasos', 'min', 'páginas', 'km', 'pasos'];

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
  final areas = {for (final x in s.habits.values) if (x.area.isNotEmpty) x.area, 'Salud', 'Mente', 'Estudio', 'Trabajo'}.toList();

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
              Text(t, style: TextStyle(color: on ? C.text : (hv ? C.text : C.muted), fontSize: Fs.sm, fontWeight: FontWeight.w500)),
            ]),
          );
      final date = DateFormat('d MMM y', 'es');

      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .86),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(h == null ? 'Nuevo hábito' : 'Editar hábito', style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
                const SizedBox(height: Sp.lg),
                Row(children: [
                  Hover(
                    onTap: () => set(() => icons = !icons),
                    r: R.md,
                    color: c.withValues(alpha: .14),
                    builder: (_) => SizedBox(width: 44, height: 44, child: Center(child: Glyph(emoji, size: 20, color: c))),
                  ),
                  const SizedBox(width: Sp.md),
                  Expanded(child: Field(controller: name, hint: quit ? '¿Qué quieres dejar?' : '¿Qué quieres hacer cada día?', autofocus: h == null)),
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
                  label('Empieza con una plantilla'),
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
                label('Tipo'),
                SegTabs<bool>(
                  items: const [(false, 'Crear un hábito', Ic.plus), (true, 'Dejar un hábito', Ic.ban)],
                  value: quit,
                  onChanged: (v) => set(() => quit = v),
                ),
                if (quit)
                  const Padding(
                    padding: EdgeInsets.only(top: Sp.sm),
                    child: Text('Cada día limpio suma a la racha. Si recaes, apúntalo con un toque: así ves la verdad y cuánto llevas.',
                        style: TextStyle(color: C.faint, fontSize: Fs.xs, height: 1.45)),
                  ),
                label('Frecuencia'),
                SegTabs<String>(
                  items: const [('days', 'Días', null), ('times', 'Veces por semana', null), ('every', 'Cada X días', null)],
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
                    child: Text(days.isEmpty || days.length == 7 ? 'Todos los días' : '${days.length} días a la semana. Los demás descansas sin romper la racha.',
                        style: const TextStyle(color: C.faint, fontSize: Fs.xs)),
                  ),
                if (freq == 'times') _Num(label: 'veces a la semana', value: times, min: 1, max: 7, onChanged: (v) => set(() => times = v)),
                if (freq == 'every') _Num(label: every == 1 ? 'día' : 'días entre una vez y la siguiente', value: every, min: 2, max: 60, onChanged: (v) => set(() => every = v)),
                label(quit ? 'Límite' : 'Objetivo diario', quit ? '0 = nada en todo el día' : null),
                Row(children: [
                  Expanded(
                    child: quit
                        ? _Num(label: 'como mucho al día', value: limit, min: 0, max: 99, onChanged: (v) => set(() => limit = v))
                        : _Num(label: '', value: goal, min: 1, max: 99999, step: goal >= 100 ? 50 : (goal >= 20 ? 5 : 1), onChanged: (v) => set(() => goal = v)),
                  ),
                  const SizedBox(width: Sp.md),
                  Flexible(child: SizedBox(width: 150, child: Field(controller: unit, hint: 'Unidad', dense: true))),
                ]),
                const SizedBox(height: Sp.sm),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final u in _units) chip(u, unit.text == u, () => set(() => unit.text = unit.text == u ? '' : u)),
                ]),
                label('Momento del día', 'para ordenar la lista'),
                SegTabs<HabitPart>(
                  dense: true,
                  items: [for (final p in HabitPart.values) (p, _partNames[p]!, null)],
                  value: part,
                  onChanged: (v) => set(() => part = v),
                ),
                label('Avisos', reminders.isEmpty ? 'sin aviso' : null),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final m in reminders)
                    Container(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      height: 32,
                      decoration: sqBox(color: C.s4, r: 999, border: C.lineSoft),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Ic.bell, size: 13, color: C.faint),
                        const SizedBox(width: 6),
                        Text(hm(m), style: const TextStyle(color: C.text, fontSize: Fs.sm, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
                        IconBtn(Ic.x, size: 24, iconSize: 12, tip: 'Quitar', onTap: () => set(() => reminders.remove(m))),
                      ]),
                    ),
                  chip('Añadir aviso', false, () async {
                    final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: reminders.isEmpty ? 9 : (reminders.last ~/ 60 + 3) % 24, minute: 0));
                    if (t != null) set(() => reminders..add(t.hour * 60 + t.minute)..sort());
                  }, icon: Ic.plus),
                ]),
                label('Por qué', 'lo verás cuando cueste'),
                Field(controller: why, hint: quit ? 'Ej.: quiero dormir mejor y ahorrar' : 'Ej.: quiero tener más energía', maxLines: 2),
                label('Área'),
                Row(children: [
                  Flexible(child: SizedBox(width: 180, child: Field(controller: area, hint: 'Salud, Estudio…', dense: true))),
                  const SizedBox(width: Sp.sm),
                  Expanded(
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final a in areas.take(5)) chip(a, area.text == a, () => set(() => area.text = area.text == a ? '' : a)),
                    ]),
                  ),
                ]),
                label('Fechas y meta'),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  chip(start == null ? 'Empieza hoy' : 'Empieza el ${date.format(start!)}', start != null, () async {
                    final d = await showDatePicker(context: ctx, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: start ?? DateTime.now());
                    if (d != null) set(() => start = d);
                  }, icon: Ic.calendarPlus),
                  chip(end == null ? 'Sin fin' : 'Termina el ${date.format(end!)}', end != null, () async {
                    final d = await showDatePicker(context: ctx, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: end ?? addDays(DateTime.now(), 30));
                    if (d != null) set(() => end = d);
                  }, icon: Ic.calendarX),
                ]),
                const SizedBox(height: Sp.sm),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final n in [0, 7, 21, 30, 66, 100, 365]) chip(n == 0 ? 'Sin meta' : '$n días', target == n, () => set(() => target = n), icon: n == 0 ? null : Ic.target),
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
                        Btn('Borrar', danger: true, ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'delete')),
                        Btn(h.archived ? 'Recuperar' : 'Archivar', ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'archive')),
                      ]),
                      const SizedBox(height: Sp.sm),
                    ],
                    dialogActions(ctx, ok: h == null ? 'Crear hábito' : 'Guardar', onOk: () => Navigator.pop(ctx, 'ok')),
                  ])
                : Row(children: [
              if (h != null) ...[
                Btn('Borrar', danger: true, ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'delete')),
                Btn(h.archived ? 'Recuperar' : 'Archivar', ghost: true, dense: true, onTap: () => Navigator.pop(ctx, 'archive')),
              ],
              const Spacer(),
              SizedBox(width: 130, child: Btn('Cancelar', pill: true, onTap: () => Navigator.pop(ctx))),
              const SizedBox(width: Sp.sm),
              SizedBox(width: 150, child: Btn(h == null ? 'Crear hábito' : 'Guardar', pill: true, primary: true, onTap: () => Navigator.pop(ctx, 'ok'))),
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
    toast(context, 'Hábito borrado', undo: true);
  } else if (r == 'archive' && h != null) {
    s.saveHabit(h..archived = !h.archived, label: h.archived ? 'Archivar hábito' : 'Recuperar hábito');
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
            IconBtn(Ic.minus, size: 34, iconSize: 14, tip: 'Menos', onTap: value - step >= min ? () => onChanged(value - step) : (value > min ? () => onChanged(min) : null)),
            SizedBox(
              width: MediaQuery.sizeOf(context).width < 600 ? 44 : 56,
              child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(color: C.text, fontSize: Fs.md, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
            ),
            IconBtn(Ic.plus, size: 34, iconSize: 14, tip: 'Más', onTap: value + step <= max ? () => onChanged(value + step) : null),
          ]),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(width: Sp.md),
          Expanded(child: Text(label, style: const TextStyle(color: C.muted, fontSize: Fs.sm))),
        ],
      ]);
}
