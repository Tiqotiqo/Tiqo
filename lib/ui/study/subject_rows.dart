part of 'study_view.dart';

class _SubjectList extends StatelessWidget {
  const _SubjectList({required this.subjects, required this.enabled, required this.onOpen});
  final List<Subject> subjects;
  final bool enabled;
  final void Function(Subject s, {String? tab}) onOpen;

  @override
  Widget build(BuildContext context) {
    final cards = StudyCards.today(), now = DateTime.now();
    DateTime when(Subject s) => s.nextExam?.date ?? DateTime(9999);
    final list = [...subjects]..sort((a, b) {
        final d = when(a).compareTo(when(b));
        return d != 0 ? d : a.name.compareTo(b.name);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, s) in list.indexed) ...[
        if (i > 0) const SizedBox(height: Sp.md),
        _DropZone(
          s: s,
          small: true,
          radius: _small(context) ? M.radius : R.xl,
          enabled: enabled,
          child: PostItTarget(
            place: 's:${s.id}',
            r: _small(context) ? M.radius : R.xl,
            mark: true,
            child: _SubjectRow(s: s, pick: studyPicks([s], [for (final c in cards) if (c.subject?.id == s.id) c], now).first, onOpen: ({tab}) => onOpen(s, tab: tab)),
          ),
        ),
      ],
    ]);
  }
}

class _SubjectRow extends StatelessWidget {
  const _SubjectRow({required this.s, required this.pick, required this.onOpen});
  final Subject s;
  final StudyPick pick;
  final void Function({String? tab}) onOpen;

  static const _fig = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(s.color)), now = DateTime.now();
    final ex = s.nextExam, days = ex == null ? null : max(0, _daysTo(ex.date));
    final cls = s.nextClass(now), avg = s.average;
    final mastered = s.topics.where((t) => t.status == 3).length;
    final label = TextStyle(fontSize: Fs.xs, height: 1.3, fontWeight: FontWeight.w600, color: C.faint);
    final small = TextStyle(fontSize: Fs.xs, height: 1.35, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: _fig);

    final name = Row(children: [
      _IconBadge(s, size: 36),
      const SizedBox(width: Sp.md),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.lg, height: 1.3, fontWeight: FontWeight.w700, letterSpacing: -.2, color: C.text)),
          Text(
            cls != null ? tr('Class ${_days[cls.$2.day - 1]} ${_clock(cls.$2.start)}', 'Clase el ${_days[cls.$2.day - 1].toLowerCase()} a las ${_clock(cls.$2.start)}') : (s.teacher.isNotEmpty ? s.teacher : (s.topics.isEmpty ? tr('No topics yet', 'Sin temas todavía') : (s.topics.length == 1 ? tr('1 topic', '1 tema') : tr('${s.topics.length} topics', '${s.topics.length} temas')))),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: small,
          ),
        ]),
      ),
    ]);

    final next = Hover(
      onTap: () => s.topics.isEmpty && pick.kind == StudyKind.focus ? onOpen(tab: 'topics') : _StudyNow.go(pick),
      r: R.md,
      scale: .985,
      color: _tint(c, .1, _paper),
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.sm, Sp.md, Sp.sm),
      builder: (h) => Row(children: [
        Icon(s.topics.isEmpty && pick.kind == StudyKind.focus ? Ic.plus : (pick.kind == StudyKind.cards ? Ic.cards : IcF.play), size: 16, color: h ? C.text : _label(c, .25)),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(s.topics.isEmpty && pick.kind == StudyKind.focus ? tr('Add its topics', 'Añade sus temas') : (pick.kind == StudyKind.focus ? tr('Study for a while', 'Estudiar un rato') : _StudyNow.title(pick)), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, height: 1.35, fontWeight: FontWeight.w600, color: C.text)),
            Text(s.topics.isEmpty && pick.kind == StudyKind.focus ? tr('And you\'ll know what to study', 'Y sabrás qué toca estudiar') : pick.why, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
          ]),
        ),
      ]),
    );

    Widget exam({bool line = false}) {
      if (ex == null) return Text(tr('No exam in sight', 'Sin examen a la vista'), style: small.copyWith(color: C.faint));
      final big = Text.rich(
        TextSpan(children: [
          TextSpan(text: days == 0 ? tr('Today', 'Hoy') : '$days', style: TextStyle(fontSize: line ? Fs.lg : Fs.x2, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -.5, color: C.text)),
          if (days != 0) TextSpan(text: days == 1 ? tr(' day', ' día') : tr(' days', ' días'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.muted)),
        ]),
        style: const TextStyle(fontFeatures: _fig),
      );
      final what = Text('${ex.title} · ${tr('${(_ready(s, ex) * 100).round()} % ready', '${(_ready(s, ex) * 100).round()} % listo')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: small);
      return line ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [big, const SizedBox(width: Sp.md), Expanded(child: what)]) : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [big, what]);
    }

    final dots = s.topics.isEmpty
        ? Text(tr('No topics yet', 'Sin temas todavía'), style: small.copyWith(color: C.faint))
        : s.topics.length > 24
            ? DotTrack(s.progress, color: c, dot: 8)
            : Wrap(spacing: 5, runSpacing: 5, children: [for (final t in s.topics) _TopicDot(status: t.status.clamp(0, 3), color: c, size: 12)]);
    final how = s.topics.isEmpty && avg == null ? null : [if (s.topics.isNotEmpty) tr('$mastered of ${s.topics.length} mastered', '$mastered de ${s.topics.length} dominados'), if (avg != null) tr('average ${gradeText(avg)}', 'media ${gradeText(avg)}')].join(' · ');

    return GestureDetector(
      onSecondaryTapUp: (d) => _subjectMenu(context, s, d.globalPosition),
      child: Hover(
        onTap: onOpen,
        r: _small(context) ? M.radius : R.xl,
        scale: .995,
        hoverColor: Colors.transparent,
        builder: (h) => _CardShell(
          hover: h,
          child: LayoutBuilder(builder: (context, box) {
            if (box.maxWidth < 820) {
              return Padding(
                padding: EdgeInsets.all(_inset(context)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  name,
                  const SizedBox(height: Sp.md),
                  next,
                  const SizedBox(height: Sp.md),
                  exam(line: true),
                  const SizedBox(height: Sp.md),
                  Row(children: [Expanded(child: dots), if (how != null) ...[const SizedBox(width: Sp.md), Text(how, style: small)]]),
                ]),
              );
            }
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: _inset(context), vertical: Sp.lg),
              child: Row(children: [
                Expanded(flex: 26, child: name),
                const SizedBox(width: Sp.lg),
                Expanded(flex: 36, child: next),
                const SizedBox(width: Sp.xl),
                Expanded(flex: 20, child: exam()),
                const SizedBox(width: Sp.lg),
                Expanded(
                  flex: 20,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [dots, if (how != null) ...[const SizedBox(height: Sp.sm), Text(how, maxLines: 1, overflow: TextOverflow.ellipsis, style: label.copyWith(fontWeight: FontWeight.w500, color: C.muted, fontFeatures: _fig))]]),
                ),
              ]),
            );
          }),
        ),
      ),
    );
  }
}
