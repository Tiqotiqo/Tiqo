part of 'study_view.dart';

extension _StudyDesk on _StudySessionState {
  Widget _desk(Subject s, BoxConstraints box, double side) {
    final w = min(box.maxWidth - side * 2, 1240.0);
    final h = min(box.maxHeight - Sp.xl, 700.0);
    final reading = _reading != null;
    final right = reading ? w * .56 : max(320.0, w * .36);
    return Align(
      alignment: const Alignment(0, -.35),
      child: SizedBox(
        width: w,
        height: h,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: right),
          duration: reduceMotion ? Duration.zero : Mo.panel,
          curve: Mo.settle,
          builder: (context, r, _) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: _deskClock(s, w - right - Sp.lg, h)),
            const SizedBox(width: Sp.lg),
            SizedBox(width: r, child: reading ? _side(s, EdgeInsets.zero) : _deskThings(s, h)),
          ]),
        ),
      ),
    );
  }

  Widget _deskClock(Subject s, double w, double h) {
    final c = pigment(Color(s.color));
    final t = _topic;
    final face = focusFace(AppState.instance);
    final locked = f.strict && f.running && !f.stopwatch;
    final working = f.stopwatch || f.phase == FocusPhase.work;
    final room = h - (face == 'brush' ? 350 : 395);
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.xl),
      child: ColoredBox(
        color: _tint(c, C.light ? .12 : .13, _paper),
        child: Stack(fit: StackFit.expand, children: [
          Positioned(
            right: 0,
            top: 0,
            width: min(w * .55, 380),
            height: min(130, h * .2),
            child: IgnorePointer(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .8]).createShader(r),
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black, Colors.transparent], stops: [.25, 1]).createShader(r),
                  child: RepaintBoundary(child: ClipRect(child: CustomPaint(painter: _CoverPainter(c, 0, s.id.hashCode, ground: false)))),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Sp.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(subjectIcon(s), size: 16, color: C.ink(c)),
                const SizedBox(width: Sp.sm),
                Flexible(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: _label(c)))),
              ]),
              Align(alignment: Alignment.centerLeft, child: _topicPick(s, t)),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      RepaintBoundary(child: FocusClock(maxWidth: min(w - Sp.xl * 2, 520), maxHeight: max(70, room), dots: 44, face: face, tint: working ? c : null)),
                      const SizedBox(height: Sp.md),
                      Text(phaseLabel(f), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: Sp.md),
              if (working) Center(child: _howLong(locked)),
              const SizedBox(height: Sp.lg),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Expanded(child: Align(alignment: Alignment.centerLeft, child: _soFar(s))),
                PlayButton(f: f, color: phaseColor(f, Tq.of(context))),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: working ? const SizedBox.shrink() : Btn(tr('Skip the break', 'Saltar descanso'), icon: Ic.skipForward, pill: true, fill: C.fill, onTap: f.skip),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _topicPick(Subject s, Topic? t) => Builder(
        builder: (b) => Tooltip(
          message: s.topics.isEmpty ? '' : tr('Change the topic', 'Cambiar de tema'),
          waitDuration: const Duration(milliseconds: 500),
          child: Transform.translate(
            offset: const Offset(-Sp.sm, 0),
            child: Hover(
              onTap: s.topics.isEmpty
                  ? null
                  : () async {
                      final box = b.findRenderObject() as RenderBox;
                      final r = await menuAt<String>(b, box.localToGlobal(Offset(0, box.size.height + 4)), [
                        MenuOpt('', tr('The whole subject', 'Toda la asignatura'), selected: t == null),
                        for (final x in s.topics) MenuOpt(x.id, x.name, selected: x.id == t?.id),
                      ]);
                      if (r != null && mounted) _turnTo(s, r.isEmpty ? null : r);
                    },
              r: R.md,
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 2),
              builder: (h) => Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(t?.name ?? tr('The whole subject', 'Toda la asignatura'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.x3, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -1, color: C.text))),
                if (s.topics.isNotEmpty) ...[const SizedBox(width: Sp.sm), Icon(Ic.chevronDown, size: 18, color: h ? C.text : C.muted)],
              ]),
            ),
          ),
        ),
      );

  void _turnTo(Subject s, String? topic) {
    flushSaves('topic:');
    widget.plan.topicId = topic;
    f.setStudy(s.id, topic: topic);
    _note.text = _topic?.note ?? '';
    refresh(() => _reading = null);
  }

  Widget _howLong(bool locked) {
    final now = f.stopwatch ? 0 : f.workMin;
    final marks = {15, 25, 50, if (now > 0) now}.toList()..sort();
    return AnimatedOpacity(
      duration: Mo.fast,
      opacity: locked ? .45 : 1,
      child: IgnorePointer(
        ignoring: locked,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final m in [...marks, 0]) ...[
            if (m != marks.first) const SizedBox(width: Sp.xs + 2),
            Builder(builder: (_) {
              final past = m > 0 && m * 60 <= f.elapsed;
              return Tooltip(
                message: m == 0 ? tr('No limit: it counts up', 'Sin tope: cuenta hacia arriba') : (past ? tr('You have already done more', 'Ya llevas más') : ''),
                child: Hover(
                  onTap: past || m == now ? null : () {
                    haptic();
                    f.setLength(m == 0 ? null : m);
                  },
                  r: R.pill,
                  scale: .97,
                  color: m == now ? C.picked : C.fill,
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2),
                  builder: (h) => SizedBox(
                    height: 32,
                    child: Center(widthFactor: 1, child: Text(m == 0 ? tr('Open-ended', 'Libre') : '$m min', style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: past ? C.dim : (m == now || h ? C.text : C.muted)))),
                  ),
                ),
              );
            }),
          ],
        ]),
      ),
    );
  }

  Widget _soFar(Subject s) {
    final m = s.log[dayKey(DateTime.now())] ?? 0;
    if (m == 0) return const SizedBox.shrink();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr('Today', 'Hoy'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.muted)),
      Text(studyTime(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.text, fontFeatures: const [FontFeature.tabularFigures()])),
    ]);
  }

  Widget _deskThings(Subject s, double h) {
    final cards = _cardsBox(s), t = _topic;
    final items = _itemsOf(s);
    final list = items.isEmpty
        ? _materialBox(s, items)
        : _Box(
            padding: EdgeInsets.symmetric(horizontal: _listPad(context)),
            child: EdgeFade(
              top: 20,
              bottom: 28,
              child: ListView(shrinkWrap: true, padding: EdgeInsets.symmetric(vertical: _listPad(context)), children: _materialRows(s, items)),
            ),
          );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (cards != null) ...[cards, const SizedBox(height: Sp.lg)],
      _materialHead(s, items),
      if (t == null) Expanded(child: Align(alignment: Alignment.topCenter, child: list)) else ConstrainedBox(constraints: BoxConstraints(maxHeight: max(90, h * .3)), child: list),
      if (t != null) ...[
        const SizedBox(height: Sp.lg),
        _SectionHead(tr('Doubts and notes', 'Dudas y apuntes')),
        Expanded(child: _doubts(s, t, fill: true)),
      ],
    ]);
  }
}
