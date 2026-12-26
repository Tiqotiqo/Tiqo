part of 'study_view.dart';

extension _Topics on _SubjectPageState {
  void openTopic(String? id) {
    if (id == null) {
      refresh(() => _openTopicId = StudyNav.topic = null);
      return;
    }
    refresh(() {
      if (_tab != 'topics') {
        _dir = _SubjectPageState._order.indexOf('topics') > _SubjectPageState._order.indexOf(_tab) ? 1 : -1;
        _tab = StudyNav.at = 'topics';
      }
      _openTopicId = StudyNav.topic = id;
      _peekKey = null;
    });
  }

  Topic? get openedTopic => _tab != 'topics' ? null : s.topics.where((t) => t.id == _openTopicId).firstOrNull;

  void addTopics(String text) {
    final list = topicsFromIndex(text);
    if (list.isEmpty) return;
    final made = [for (final t in list) Topic(id: Vault.instance.newId(), name: t.name, note: t.inside.isEmpty ? '' : t.inside.map((x) => '- $x').join('\n'))];
    s.topics.addAll(made);
    _topic.clear();
    _save();
    haptic(true);
    if (made.length > 1) {
      toast(context, tr('${made.length} topics created', '${made.length} temas creados'), onUndo: () {
        s.topics.removeWhere(made.contains);
        Vault.instance.saveSubject(s);
      });
    }
    if (!touchUI(context)) _topicFocus.requestFocus();
  }

  void setTopicStatus(Topic t, int to) {
    t.status = to;
    t.last = DateTime.now();
    _save();
  }

  void exercise(Topic t, bool ok) {
    haptic();
    t.exercises++;
    if (ok) t.exercisesOk++;
    _save();
  }

  void removeTopic(Topic t) {
    final at = s.topics.indexOf(t);
    if (at < 0) return;
    final inside = [for (final x in s.items) if (x.topicId == t.id) x];
    for (final x in inside) {
      x.topicId = null;
    }
    s.topics.remove(t);
    if (_openTopicId == t.id) _openTopicId = StudyNav.topic = null;
    _save();
    toast(context, inside.isEmpty ? tr('${t.name} removed', '${t.name}: quitado') : tr('${t.name} removed. What it had is still in Materials', '${t.name}: quitado. Lo que tenía sigue en Materiales'), onUndo: () {
      if (s.topics.contains(t)) return;
      s.topics.insert(min(at, s.topics.length), t);
      for (final x in inside) {
        x.topicId = t.id;
      }
      Vault.instance.saveSubject(s);
    });
  }

  Future<void> topicMenu(Topic t, Offset at) async {
    final st = t.status.clamp(0, 3);
    final r = await menuAt<String>(context, at, [
      MenuOpt('study', tr('Study it', 'Estudiarlo'), icon: IcF.play),
      MenuOpt('ask', tr('Have Tiqo explain it', 'Que me lo explique Tiqo'), icon: Ic.chatAi),
      for (var i = 0; i < 4; i++) MenuOpt('s$i', topicStates[i], selected: st == i, divider: i == 0),
      MenuOpt('ok', tr('Exercise right', 'Ejercicio bien'), icon: Ic.check, divider: true),
      MenuOpt('ko', tr('Exercise wrong', 'Ejercicio fallado'), icon: Ic.close),
      if (t.exercises > 0) MenuOpt('undo', tr('Undo last exercise', 'Deshacer último ejercicio'), icon: Ic.rotateCcw),
      MenuOpt('rename', tr('Rename', 'Renombrar'), icon: Ic.pencil, divider: true),
      MenuOpt('delete', tr('Remove topic', 'Quitar tema'), icon: Ic.trash2, danger: true),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'study':
        study(t);
      case 'ask':
        _ai(tr('Explain the topic "${t.name}" clearly, with an example and a 5-point summary at the end.${t.note.isEmpty ? '' : ' My notes on the topic: ${t.note}'}', 'Explícame el tema «${t.name}» de forma clara, con un ejemplo y un resumen final de 5 puntos.${t.note.isEmpty ? '' : ' Mis notas del tema: ${t.note}'}'));
      case 'ok' || 'ko':
        exercise(t, r == 'ok');
      case 'undo':
        t.exercises--;
        t.exercisesOk = min(t.exercisesOk, t.exercises);
        _save();
      case 'rename':
        final to = await askText(context, tr('Rename topic', 'Renombrar tema'), initial: t.name);
        if (to == null || to.trim().isEmpty) return;
        t.name = to.trim();
        _save();
      case 'delete':
        removeTopic(t);
      default:
        setTopicStatus(t, int.parse(r.substring(1)));
    }
  }

  Widget _topics(Color c) {
    final t = openedTopic;
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : Mo.panel,
      reverseDuration: reduceMotion ? Duration.zero : const Duration(milliseconds: 90),
      switchInCurve: Mo.enter,
      switchOutCurve: Mo.exit,
      layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
      child: t == null
          ? KeyedSubtree(key: const ValueKey('topic-list'), child: _topicList(c))
          : BackLayer(key: ValueKey(t.id), hideDock: false, onBack: () => openTopic(null), child: _TopicPage(p: this, t: t)),
    );
  }

  Widget _topicList(Color c) {
    if (s.topics.isEmpty) return ListView(padding: _pad, children: [_FirstTopics(this)]);
    final all = StudyCards.of(s);
    final todo = <String, int>{};
    for (final t in _tasksOf(s)) {
      final at = t.isOpen ? _TaskSpot.topic(s, t) : null;
      if (at != null) todo[at] = (todo[at] ?? 0) + 1;
    }
    final next = studyPicks([s], const [], DateTime.now()).where((p) => p.topic != null).firstOrNull;
    final r = BorderRadius.circular(_rowR(context));
    return ListView(padding: _pad, children: [
      _IndexField(this),
      const SizedBox(height: Sp.lg),
      _Box(
        padding: EdgeInsets.all(_listPad(context)),
        child: ReorderableListView(
          shrinkWrap: true,
          buildDefaultDragHandles: false,
          physics: const NeverScrollableScrollPhysics(),
          onReorderStart: (_) => HapticFeedback.selectionClick(),
          proxyDecorator: (child, i, a) => AnimatedBuilder(
            animation: a,
            child: child,
            builder: (_, child) {
              final v = Mo.enter.transform(a.value);
              return Transform.scale(
                scale: 1 + .02 * v,
                child: Material(color: Colors.transparent, child: DecoratedBox(decoration: BoxDecoration(color: Color.lerp(M.card, M.card2, v), borderRadius: r, boxShadow: Sh.lifted), child: child)),
              );
            },
          ),
          onReorder: (a, b) {
            if (b > a) b--;
            s.topics.insert(b, s.topics.removeAt(a));
            _save();
          },
          children: [
            for (final (i, t) in s.topics.indexed)
              AnimatedContainer(
                key: ValueKey(t.id),
                duration: Mo.fast,
                decoration: BoxDecoration(color: _dropTopic == t.id ? _tint(c, .24, C.s3) : Colors.transparent, borderRadius: r),
                child: KeyedSubtree(key: _rowKeys[t.id] ??= GlobalKey(), child: _TopicRow(p: this, t: t, index: i, color: c, things: _thingsIn(s, t.id, cards: all), tasks: todo[t.id] ?? 0, next: next?.topic == t ? next!.why : null)),
              ),
          ],
        ),
      ),
    ]);
  }
}

class _IndexField extends StatelessWidget {
  const _IndexField(this.p, {this.tall = false});
  final _SubjectPageState p;
  final bool tall;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([p._topic, p._topicFocus]),
        builder: (context, _) {
          final n = topicsFromIndex(p._topic.text).length, phone = _small(context);
          final on = p._topicFocus.hasFocus;
          final h = touchUI(context) ? 44.0 : 36.0;
          return AnimatedContainer(
            duration: Mo.fast,
            constraints: BoxConstraints(minHeight: h),
            padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
            decoration: BoxDecoration(
              color: tall ? C.fill : (pageFill(context) ?? C.fill),
              borderRadius: BorderRadius.circular(tall ? R.lg : h / 2),
              border: Border.all(color: on ? C.lineStrong : Colors.transparent),
            ),
            child: Row(crossAxisAlignment: tall || p._topic.text.contains('\n') ? CrossAxisAlignment.end : CrossAxisAlignment.center, children: [
              Expanded(
                child: TextField(
                  controller: p._topic,
                  focusNode: p._topicFocus,
                  minLines: tall ? 3 : 1,
                  maxLines: 10,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  onSubmitted: p.addTopics,
                  onEditingComplete: () {},
                  cursorColor: C.text,
                  style: TextStyle(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w500, color: C.text),
                  decoration: InputDecoration(
                    hintText: tall ? tr('Kinematics\nDynamics\nWaves', 'Cinemática\nDinámica\nOndas') : (phone ? tr('Add topic', 'Añadir tema') : tr('Add a topic, or paste the whole syllabus', 'Añade un tema, o pega el índice entero')),
                    hintMaxLines: 3,
                    hintStyle: TextStyle(color: C.faint, fontWeight: FontWeight.w500),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: tall ? Sp.md : (h - 22) / 2),
                  ),
                ),
              ),
              if (n > 0 && (!tall)) ...[
                const SizedBox(width: Sp.sm),
                Padding(padding: const EdgeInsets.symmetric(vertical: Sp.xs), child: Btn(n == 1 ? tr('Create', 'Crear') : tr('Create $n topics', 'Crear $n temas'), dense: true, primary: n > 1, onTap: () => p.addTopics(p._topic.text))),
              ],
            ]),
          );
        },
      );
}

class _FirstTopics extends StatelessWidget {
  const _FirstTopics(this.p);
  final _SubjectPageState p;

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(p.s.color)), small = _small(context);
    final say = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('A topic is a folder for one part of the course', 'Un tema es una carpeta para una parte del curso'), style: TextStyle(fontSize: small ? Fs.xl : Fs.x2, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.5, color: C.text)),
      const SizedBox(height: Sp.sm),
      Text(tr('Keep everything about it together: PDFs, photos of the book, notes, links, cards and tasks. Mark how you are doing and you\'ll know what to study next.', 'Junta dentro todo lo suyo: PDF, fotos del libro, apuntes, enlaces, tarjetas y tareas. Marca cómo lo llevas y sabrás qué toca estudiar.'), style: TextStyle(fontSize: Fs.md, height: 1.5, fontWeight: FontWeight.w500, color: C.muted)),
      const SizedBox(height: Sp.lg),
      Wrap(spacing: Sp.lg, runSpacing: Sp.sm, children: [
        for (var i = 0; i < 4; i++)
          Row(mainAxisSize: MainAxisSize.min, children: [
            _TopicDot(status: i, color: c, size: 14),
            const SizedBox(width: Sp.sm),
            Text(topicStates[i], style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: C.text2)),
          ]),
      ]),
    ]);
    final write = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Write them, or paste the course index', 'Escríbelos, o pega el índice del curso'), style: TextStyle(fontSize: Fs.sm, height: 1.3, fontWeight: FontWeight.w600, color: C.muted)),
      const SizedBox(height: Sp.sm),
      _IndexField(p, tall: true),
      const SizedBox(height: Sp.md),
      ListenableBuilder(
        listenable: p._topic,
        builder: (_, _) {
          final n = topicsFromIndex(p._topic.text).length;
          return Align(
            alignment: Alignment.centerLeft,
            child: n == 0
                ? Btn(tr('Start with Topics 1, 2 and 3', 'Empezar con Tema 1, 2 y 3'), icon: Ic.plus, pill: true, onTap: () => p.addTopics([for (var i = 1; i < 4; i++) tr('Topic $i', 'Tema $i')].join('\n')))
                : Btn(n == 1 ? tr('Create the topic', 'Crear el tema') : tr('Create $n topics', 'Crear $n temas'), icon: Ic.check, primary: true, pill: true, onTap: () => p.addTopics(p._topic.text)),
          );
        },
      ),
    ]);
    return _Box(
      child: LayoutBuilder(
        builder: (_, box) => box.maxWidth > 720
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: say), const SizedBox(width: Sp.x3), Expanded(child: write)])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [say, const SizedBox(height: Sp.xl), write]),
      ),
    );
  }
}

class _TopicRow extends StatelessWidget {
  const _TopicRow({required this.p, required this.t, required this.index, required this.color, required this.things, required this.tasks, this.next});
  final _SubjectPageState p;
  final Topic t;
  final int index;
  final Color color;
  final List<_Thing> things;
  final int tasks;

  final String? next;

  @override
  Widget build(BuildContext context) {
    final touch = touchUI(context), small = _small(context), st = t.status.clamp(0, 3);
    const fig = [FontFeature.tabularFigures()];
    final inside = things.isEmpty ? (t.note.isEmpty ? (tasks > 0 ? '' : tr('Empty for now', 'Vacío de momento')) : plainLine(t.note.split('\n').first)) : _inside(things);
    final sub = [if (small) topicStates[st], if (inside.isNotEmpty) inside, if (tasks > 0) tr('$tasks to do', tasks == 1 ? '1 tarea' : '$tasks tareas'), if (t.exercises > 0) tr('${t.exercisesOk} of ${t.exercises} exercises', '${t.exercisesOk} de ${t.exercises} ejercicios')].join(' · ');
    final faces = small ? const <_Thing>[] : [for (final x in things) if (!x.lost && const {'photo', 'doc', 'book', 'sketch'}.contains(x.kind)) x].take(3).toList();
    final mark = Tooltip(
      message: '${topicStates[st]} · ${tr('click to move forward', 'pulsa para avanzar')}',
      waitDuration: const Duration(milliseconds: 400),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            haptic();
            p.setTopicStatus(t, (st + 1) % 4);
          },
          child: SizedBox(width: small ? 36 : 32, height: 40, child: Align(alignment: Alignment.centerLeft, child: _TopicMark(status: st, color: color, size: small ? 22 : 20))),
        ),
      ),
    );
    final row = Hover(
      onTap: () => p.openTopic(t.id),
      onSecondary: (at) => p.topicMenu(t, at),
      r: _rowR(context),
      padding: EdgeInsets.fromLTRB(_rowPad(context), Sp.sm, small ? Sp.xs : _rowPad(context) - Sp.xs, Sp.sm),
      builder: (h) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(children: [
          if (!small)
            ReorderableDragStartListener(
              index: index,
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: SizedBox(
                  width: 32,
                  height: 40,
                  child: Stack(alignment: Alignment.centerLeft, children: [
                    AnimatedOpacity(duration: Mo.fast, opacity: h && !touch ? 0 : 1, child: Text('${index + 1}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.dim, fontFeatures: fig))),
                    AnimatedOpacity(duration: Mo.fast, opacity: h && !touch ? 1 : 0, child: Icon(Ic.mDragIndicator, size: 16, color: C.faint)),
                  ]),
                ),
              ),
            ),
          mark,
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(t.name, maxLines: small ? 2 : 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.base, height: 1.3, fontWeight: FontWeight.w600, color: C.text)),
              const SizedBox(height: 2),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w500, color: C.faint, fontFeatures: fig)),
            ]),
          ),
          for (final x in faces) ...[
            const SizedBox(width: Sp.xs + 2),
            Container(
              width: 44,
              height: 34,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: C.fill, borderRadius: BorderRadius.circular(R.xs)),
              foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(R.xs), border: Border.all(color: C.line)),
              child: _ThingFace(x, color: color, mini: true),
            ),
          ],
          if (next != null) ...[
            SizedBox(width: small ? Sp.xs : Sp.lg),
            small
                ? Semantics(
                    button: true,
                    label: tr('Start with ${t.name}', 'Empezar por ${t.name}'),
                    child: GestureDetector(key: const ValueKey('topic-next'), behavior: HitTestBehavior.opaque, onTap: () => p.study(t), child: SizedBox(width: 40, height: 40, child: Icon(IcF.play, size: 17, color: C.text))),
                  )
                : Tooltip(message: next!, child: Btn(tr('Start here', 'Empieza por este'), key: const ValueKey('topic-next'), icon: IcF.play, dense: true, onTap: () => p.study(t))),
          ],
          if (!small) SizedBox(width: 92, child: Text(topicStates[st], textAlign: TextAlign.end, style: TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w600, color: st == 3 ? C.text2 : C.faint))),
          SizedBox(width: small ? 0 : Sp.sm),
          Opacity(
            opacity: h || touch ? 1 : 0,
            child: Builder(builder: (b) => IconBtn(Ic.ellipsis, size: touch ? 40 : 28, iconSize: 16, tip: tr('Topic options', 'Opciones del tema'), onTap: () => p.topicMenu(t, p._below(b)))),
          ),
        ]),
      ),
    );
    return small ? ReorderableDelayedDragStartListener(index: index, child: row) : row;
  }
}
