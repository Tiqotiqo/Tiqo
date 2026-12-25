part of 'study_view.dart';

List<Task> _tasksOf(Subject s) {
  final slug = _slug(s);
  return [for (final t in AppState.instance.tasks.values) if (t.tags.contains(slug) && !t.template && !t.inTrash) t];
}

Task _newTask(Subject s, String text, {DateTime? day, String? at}) {
  final st = AppState.instance, slug = _slug(s);
  late Task made;
  st.group(tr('Add task', 'Añadir tarea'), () {
    final p = parseQuick(text.trim(), DateTime.now(), listNames: [for (final l in st.activeLists) l.name]);
    made = st.addParsed(p, day: day);
    if (!made.tags.contains(slug)) st.update(made, (t) => t.tags = [...t.tags, slug]);
  });
  if (at != null) _TaskSpot.put(s, made.id, at);
  return made;
}

abstract final class _TaskSpot {
  static String _key(Subject s) => 'studyTaskAt:${s.id}';
  static Map _all(Subject s) => AppState.instance.setting<Map>(_key(s), const {});

  static void put(Subject s, String id, String at) => AppState.instance.setSetting(_key(s), {
        for (final e in _all(s).entries)
          if (AppState.instance.tasks.containsKey('${e.key}'.split(' ').first)) e.key: e.value,
        '$id ${at[0]}': at.substring(2),
      });

  static String? topic(Subject s, Task t) {
    final own = _all(s)['${t.id} t'];
    if (own is String) return s.topics.any((x) => x.id == own) ? own : null;
    final name = foldText(t.title);
    return ([for (final x in s.topics) if (x.name.trim().length > 2 && RegExp('(^|\\W)${RegExp.escape(foldText(x.name.trim()))}(\\W|\$)').hasMatch(name)) x]..sort((a, b) => b.name.length - a.name.length)).firstOrNull?.id;
  }

  static String? exam(Subject s, Task t) {
    final own = _all(s)['${t.id} e'];
    if (own is String) return s.exams.any((x) => x.id == own) ? own : null;
    final text = foldText('${t.title} ${t.notes}');
    return ([for (final x in s.exams) if (x.title.trim().length > 2 && RegExp('(^|\\W)${RegExp.escape(foldText(x.title.trim()))}(\\W|\$)').hasMatch(text)) x]..sort((a, b) => b.title.length - a.title.length)).firstOrNull?.id;
  }
}

typedef _TaskGroup = ({String key, String name, String? meta, List<Task> tasks});

class _TasksTab extends StatefulWidget {
  const _TasksTab(this.p);
  final _SubjectPageState p;

  @override
  State<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<_TasksTab> {
  String _show = 'open';
  String? _over;
  String? _adding;
  final _in = TextEditingController();

  _SubjectPageState get p => widget.p;
  Subject get s => p.s;

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  List<_TaskGroup> _groups(List<Task> list, String by) {
    if (by == 'topic' || by == 'exam') {
      final topic = by == 'topic';
      final of = {for (final t in list) t: topic ? _TaskSpot.topic(s, t) : _TaskSpot.exam(s, t)};
      final open = _show == 'open';
      final exams = [...s.exams]..sort((a, b) => a.date.compareTo(b.date));
      return [
        if (topic)
          for (final x in s.topics) (key: 't:${x.id}', name: x.name, meta: null, tasks: [for (final t in list) if (of[t] == x.id) t])
        else
          for (final x in exams)
            if (open && _daysTo(x.date) >= 0 || of.containsValue(x.id)) (key: 'e:${x.id}', name: x.title, meta: _inDays(_daysTo(x.date)), tasks: [for (final t in list) if (of[t] == x.id) t]),
        (key: topic ? 't:' : 'e:', name: topic ? tr('No topic', 'Sin tema') : tr('No exam', 'Sin examen'), meta: null, tasks: [for (final t in list) if (of[t] == null) t]),
      ].where((g) => g.tasks.isNotEmpty || (open && g.key.length > 2 && s.topics.length <= 12)).toList();
    }
    final today = dateOnly(DateTime.now());
    int slot(Task t) {
      if (_show != 'open') {
        final ago = _dayDiff(today, t.completedAt ?? t.updatedAt);
        return ago <= 0 ? 0 : (ago < 7 ? 1 : 2);
      }
      if (t.due == null) return 4;
      final d = _dayDiff(t.due!, today);
      return d < 0 ? 0 : (d == 0 ? 1 : (d < 7 ? 2 : 3));
    }

    final names = _show != 'open'
        ? [tr('Today', 'Hoy'), tr('Last 7 days', 'Últimos 7 días'), tr('Before', 'Antes')]
        : [tr('Overdue', 'Vencidas'), tr('Today', 'Hoy'), tr('Next 7 days', 'Próximos 7 días'), tr('Later', 'Más adelante'), tr('No date', 'Sin fecha')];
    return [
      for (final (i, n) in names.indexed)
        if (list.any((t) => slot(t) == i)) (key: 'd:$i', name: n, meta: null, tasks: [for (final t in list) if (slot(t) == i) t]),
    ];
  }

  bool _takes(String key) => key[0] != 'd' || (_show == 'open' && (key == 'd:1' || key == 'd:4'));

  void _drop(String id, String key) {
    final st = AppState.instance, t = st.tasks[id];
    setState(() => _over = null);
    if (t == null) return;
    haptic(true);
    if (key[0] != 'd') return _TaskSpot.put(s, id, key);
    st.update(t, (t) => key == 'd:4' ? (t..hasTime = false).due = null : moveKeepingTime(t, dateOnly(DateTime.now()), DateTime.now()));
  }

  @override
  Widget build(BuildContext context) {
    final st = AppState.instance, small = _small(context), c = pigment(Color(s.color));
    final all = _tasksOf(s);
    final open = [for (final t in all) if (t.shownOpen) t]..sort((a, b) => (a.due ?? DateTime(9999)).compareTo(b.due ?? DateTime(9999)));
    int late(Task a, Task b) => (b.completedAt ?? b.updatedAt).compareTo(a.completedAt ?? a.updatedAt);
    final done = [for (final t in all) if (t.isDone && !t.shownOpen) t]..sort(late), left = [for (final t in all) if (t.status == TaskStatus.wontDo && !t.shownOpen) t]..sort(late);
    final by = st.setting<String>('studyTasksBy', 'date');
    final list = switch (_show) { 'done' => done, 'left' => left, _ => open };
    final groups = _groups(list, by);
    final sort = SegTabs<String>(
      dense: true,
      items: [('date', tr('By date', 'Por fecha'), null), ('topic', tr('By topic', 'Por tema'), null), ('exam', tr('By exam', 'Por examen'), null)],
      value: by,
      onChanged: (v) => st.setSetting('studyTasksBy', v),
    );
    final show = _Filters([
      for (final (k, l, n) in [('open', tr('To do', 'Pendientes'), open.where((t) => t.isOpen).length), ('done', tr('Done', 'Hechas'), done.length + open.where((t) => t.isDone).length), ('left', tr('Given up', 'Abandonadas'), left.length + open.where((t) => t.status == TaskStatus.wontDo).length)])
        _Filter(l, on: _show == k, count: n, onTap: () => setState(() => _show = k)),
    ], color: c);
    return ListView(padding: p._pad, children: [
      Field(
        fill: pageFill(context),
        controller: p._task,
        focus: p._taskFocus,
        dense: true,
        hint: small ? tr('New ${s.name} task', 'Nueva tarea de ${s.name}') : tr('New ${s.name} task: hand in the problems on Friday…', 'Nueva tarea de ${s.name}: entregar los problemas el viernes…'),
        icon: Ic.plus,
        onSubmit: (t) {
          if (t.trim().isEmpty) return;
          _newTask(s, t);
          p._task.clear();
          setState(() => _show = 'open');
          if (!touchUI(context)) p._taskFocus.requestFocus();
        },
      ),
      const SizedBox(height: Sp.md),
      if (small) ...[show, const SizedBox(height: Sp.sm), sort] else Row(children: [Expanded(child: show), const SizedBox(width: Sp.md), sort]),
      if (list.isEmpty && (by == 'date' || _show != 'open' || groups.isEmpty)) ...[
        const SizedBox(height: Sp.lg),
        switch (_show) {
          'done' => _Blank(color: c, icon: Ic.circleCheck, title: tr('Nothing done yet', 'Aún no hay ninguna hecha'), text: tr('What you finish for ${s.name} is kept here.', 'Lo que termines de ${s.name} se queda guardado aquí.')),
          'left' => _Blank(color: c, icon: Ic.x, title: tr('Nothing given up', 'Ninguna abandonada'), text: tr('If a task is no longer worth it, mark it as "won\'t do" from its menu. It stays here, out of the way.', 'Si una tarea ya no merece la pena, márcala como abandonada desde su menú. Se queda aquí, sin estorbar.')),
          _ => _Blank(color: c, icon: Ic.circleCheck, title: tr('No pending tasks', 'Sin tareas pendientes'), text: tr('Write above what you have to hand in or do. A date is enough to see it on its day.', 'Escribe arriba lo que tengas que entregar o hacer. Con una fecha, saldrá en su día.')),
        },
      ] else
        for (final g in groups) ...[SizedBox(height: g == groups.first || g.tasks.isEmpty ? Sp.xl : _gap(context)), _group(g, by)],
    ]);
  }

  Widget _group(_TaskGroup g, String by) {
    final c = pigment(Color(s.color)), can = _takes(g.key), adds = _show == 'open' && g.key[0] != 'd' && g.key.length > 2;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) {
        if (!can || g.tasks.any((t) => t.id == d.data) || !AppState.instance.tasks.containsKey(d.data)) return false;
        setState(() => _over = g.key);
        return true;
      },
      onLeave: (_) => setState(() => _over = _over == g.key ? null : _over),
      onAcceptWithDetails: (d) => _drop(d.data, g.key),
      builder: (_, _, _) => AnimatedContainer(
        duration: Mo.fast,
        foregroundDecoration: BoxDecoration(color: _over == g.key ? c.withValues(alpha: .12) : Colors.transparent, borderRadius: BorderRadius.circular(R.xl)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _SectionHead(
            g.name,
            meta: [if (g.tasks.isNotEmpty) '${g.tasks.length}', ?g.meta].join(' · '),
            trailing: !adds
                ? null
                : IconBtn(Ic.plus, tip: tr('Add a task here', 'Añadir una tarea aquí'), onTap: () {
                    _in.clear();
                    setState(() => _adding = _adding == g.key ? null : g.key);
                  }),
          ),
          if (_adding == g.key && adds)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.sm),
              child: Field(
                controller: _in,
                autofocus: true,
                fill: pageFill(context),
                dense: true,
                icon: Ic.plus,
                hint: tr('A task for ${g.name}', 'Una tarea de ${g.name}'),
                onSubmit: (t) {
                  if (t.trim().isEmpty) return setState(() => _adding = null);
                  _newTask(s, t, at: g.key);
                  _in.clear();
                },
              ),
            ),
          if (g.tasks.isEmpty) Text(touchUI(context) ? tr('Nothing pending', 'Nada pendiente') : tr('Nothing pending. Drag a task here to move it.', 'Nada pendiente. Arrastra una tarea hasta aquí para pasarla.'), style: TextStyle(fontSize: Fs.sm, height: 1.4, fontWeight: FontWeight.w500, color: C.faint)) else p._tasksBox(g.tasks, showDate: true, drag: _show == 'open'),
        ]),
      ),
    );
  }
}
