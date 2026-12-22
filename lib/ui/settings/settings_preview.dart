part of 'settings_view.dart';

/// Lo que cambia cada opción, visto en el momento. Al pasar por una fila se marca su trozo.
Widget? _previewFor(String sec, {bool phone = false}) => switch (sec) {
      'apariencia' => _LookPreview(phone: phone),
      'fondo' => const _BackPreview(),
      'barra' => const _SidePreview(),
      'secciones' => phone ? null : const _RailPreview(),
      'tareas' => const _TasksPreview(),
      'avisos' => const _RemindPreview(),
      'asistente' => const _TiqoPreview(),
      'organizar' => phone ? null : const _TagsPreview(),
      'datos' => phone ? null : const _DataPreview(),
      _ => null,
    };

class _Spot extends StatelessWidget {
  const _Spot(this.ids, {required this.child, this.r = R.sm, this.grow = 4});
  final Set<String> ids;
  final Widget child;
  final double r;
  final double grow;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: _spot,
        child: child,
        builder: (_, at, child) {
          final on = ids.contains(at);
          return Stack(clipBehavior: Clip.none, children: [
            child!,
            Positioned(
              left: -grow,
              top: -grow,
              right: -grow,
              bottom: -grow,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: on ? Mo.fast : Mo.slow,
                  opacity: on ? 1 : 0,
                  child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(r), border: Border.all(color: C.text2, width: 1.5))),
                ),
              ),
            ),
          ]);
        },
      );
}

class _Stage extends StatelessWidget {
  const _Stage({required this.child, this.height, this.pad = const EdgeInsets.all(Sp.md)});
  final Widget child;
  final double? height;
  final EdgeInsets pad;

  @override
  Widget build(BuildContext context) => Semantics(
        label: tr('Preview', 'Vista previa'),
        child: Container(
          height: height,
          padding: pad,
          decoration: BoxDecoration(color: MediaQuery.sizeOf(context).width < 600 ? M.card : C.bg, borderRadius: BorderRadius.circular(MediaQuery.sizeOf(context).width < 600 ? M.radius : R.x2)),
          child: child,
        ),
      );
}

const _label = TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.faint);

class _Check extends StatelessWidget {
  const _Check(this.done, this.color);
  final bool done;
  final Color color;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Mo.base,
        width: 18,
        height: 18,
        decoration: BoxDecoration(shape: BoxShape.circle, color: done ? color : Colors.transparent, border: Border.all(color: done ? color : C.dim, width: 1.6)),
        child: done ? Icon(Ic.mCheck, size: 11, color: onAccent(color)) : null,
      );
}

class _LookPreview extends StatelessWidget {
  const _LookPreview({this.phone = false});
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final accent = Tq.of(context).accent;
    final flat = !phone && s.setting('frame', 'cards') == 'flat';
    final r = flat ? 0.0 : s.setting<num>('cornerRadius', 20.0).toDouble();
    final now = DateTime.now();
    final from = addDays(dateOnly(now), -((now.weekday - s.weekStart) % 7));
    Widget box(Widget child, {EdgeInsets pad = const EdgeInsets.all(Sp.lg)}) => AnimatedContainer(
          duration: Mo.base,
          curve: Mo.enter,
          padding: phone ? EdgeInsets.zero : pad,
          decoration: BoxDecoration(color: phone ? null : C.s2, borderRadius: BorderRadius.circular(r)),
          child: child,
        );
    final week = _Spot(
      const {'acento'},
      child: Row(children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Column(children: [
              Text(DateFormat('EEEEE', Lang.code).format(addDays(from, i)).toUpperCase(), style: const TextStyle(fontSize: Fs.micro, color: C.dim, fontWeight: FontWeight.w600)),
              const SizedBox(height: Sp.xs),
              AnimatedContainer(
                duration: Mo.base,
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: addDays(from, i) == dateOnly(now) ? accent : null),
                child: Text('${addDays(from, i).day}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: addDays(from, i) == dateOnly(now) ? onAccent(accent) : C.muted)),
              ),
            ]),
          ),
      ]),
    );
    Widget task(String t, Color c, {String? meta}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: Sp.sm - 1),
          child: Row(children: [
            const _Check(false, C.text),
            const SizedBox(width: Sp.md),
            Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.text))),
            if (meta != null) Padding(padding: const EdgeInsets.only(left: Sp.sm), child: Text(meta, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
            const SizedBox(width: Sp.sm),
            Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          ]),
        );
    final first = box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: _Spot(const {'texto'}, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Today', 'Hoy'), style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: C.text, height: 1.15)),
            Text(toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(now)), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
          ])),
        ),
        _Spot(
          const {'tiqo'},
          child: AnimatedSize(
            duration: Mo.slow,
            curve: Mo.enter,
            child: s.setting('mascot', true) ? const Mascot(size: 44) : const SizedBox(height: 44),
          ),
        ),
      ]),
      const SizedBox(height: Sp.lg),
      week,
      if (!phone) ...[
        const SizedBox(height: Sp.md),
        task(tr('Hand in the assignment', 'Entregar la práctica'), C.blue, meta: fmtMinutes(17 * 60)),
        task(tr('Call Ana', 'Llamar a Ana'), C.rose),
      ],
    ]));
    final second = box(
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Focus', style: _label),
            const SizedBox(height: Sp.sm),
            _Spot(const {'acento'}, child: DotTrack(.62, color: accent)),
          ]),
        ),
        const SizedBox(width: Sp.lg),
        Text('15:30', style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [ui.FontFeature.tabularFigures()])),
      ]),
    );
    return _Stage(
      pad: phone ? const EdgeInsets.all(Sp.lg) : (flat ? EdgeInsets.zero : const EdgeInsets.all(Sp.sm + 2)),
      child: _Spot(
        const {'todo'},
        r: R.x2,
        grow: 0,
        child: _Spot(
          const {'esquinas'},
          r: r + 2,
          grow: 2,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(flat ? R.x2 : r),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              first,
              if (!phone) ...[AnimatedContainer(duration: Mo.base, height: flat ? 1 : Sp.sm, color: flat ? C.s6 : Colors.transparent), second],
            ]),
          ),
        ),
      ),
    );
  }
}

class _BackPreview extends StatelessWidget {
  const _BackPreview();

  @override
  Widget build(BuildContext context) {
    final w = context.watch<Wallpaper>();
    final glass = context.watch<AppState>().setting('layout', 'studio') == 'glass';
    Widget bar(double f, double o) => FractionallySizedBox(
          widthFactor: f,
          alignment: Alignment.centerLeft,
          child: Container(height: 6, margin: const EdgeInsets.only(bottom: Sp.sm), decoration: BoxDecoration(color: Colors.white.withValues(alpha: o), borderRadius: BorderRadius.circular(3))),
        );
    final fill = glass ? Colors.white.withValues(alpha: .05) : (w.hasImage ? C.s2.withValues(alpha: .4 + .6 * w.rawPanelDim) : C.s2);
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.x2),
      child: SizedBox(
        height: 228,
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: C.bg),
          if (w.kind != 'solid' && !w.hasImage) const _MiniApp(glass: true, bare: true),
          if (w.hasImage) const RepaintBoundary(child: Backdrop(textured: true)),
          Padding(
            padding: const EdgeInsets.all(Sp.md),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Column(children: [
                for (var i = 0; i < 6; i++) Container(width: 8, height: 8, margin: const EdgeInsets.only(top: Sp.sm, bottom: Sp.xs), decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: i == 1 ? .8 : .22))),
              ]),
              const SizedBox(width: Sp.md),
              Expanded(
                child: AnimatedContainer(
                  duration: Mo.base,
                  padding: const EdgeInsets.all(Sp.lg),
                  decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(R.md)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(tr('Today', 'Hoy'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.5, color: C.text)),
                    const SizedBox(height: Sp.md),
                    bar(.9, .3),
                    bar(.6, .16),
                    const SizedBox(height: Sp.xs),
                    bar(.75, .3),
                    bar(.5, .16),
                  ]),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _SidePreview extends StatelessWidget {
  const _SidePreview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final left = s.setting('sideSide', 'left') == 'left';
    final cols = s.setting('essCols', 3);
    final counts = s.setting('sideCounts', true);
    final ids = s.setting<List>('essentials', const ['today', 'upcoming', 'calendar', 'inbox', 'habits', 'focus']).cast<String>();
    final ess = [for (final id in ids) ...allEssentials.where((e) => e.id == id)];
    final lists = s.activeLists.take(4).toList();
    return _Stage(
      height: 308,
      pad: const EdgeInsets.all(Sp.sm + 2),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth * (s.setting<num>('sideWidth', 264.0) / 264 * .52).clamp(.4, .68);
        const gap = 6.0;
        final tile = (w - Sp.sm * 2 - gap * (cols - 1)) / cols;
        final side = _Spot(
          const {'lado'},
          r: R.md + 3,
          grow: 3,
          child: Container(
            padding: const EdgeInsets.all(Sp.sm),
            decoration: BoxDecoration(color: C.s2, borderRadius: BorderRadius.circular(R.md)),
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: double.infinity,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Spot(
                    const {'accesos'},
                    grow: 2,
                    child: Wrap(spacing: gap, runSpacing: gap, children: [
                      for (final e in ess)
                        AnimatedContainer(
                          key: ValueKey(e.id),
                          duration: Mo.base,
                          curve: Mo.enter,
                          width: tile,
                          height: 30,
                          decoration: BoxDecoration(color: e.id == 'today' ? C.picked : C.s6, borderRadius: BorderRadius.circular(R.xs)),
                          child: Icon(e.icon, size: 14, color: e.id == 'today' ? C.text : C.muted),
                        ),
                    ]),
                  ),
                  const SizedBox(height: Sp.md),
                  for (final l in lists)
                    SizedBox(
                      height: 26,
                      child: Row(children: [
                        Container(width: 7, height: 7, margin: const EdgeInsets.symmetric(horizontal: Sp.xs), decoration: BoxDecoration(color: l.colorValue, shape: BoxShape.circle)),
                        const SizedBox(width: Sp.xs),
                        Expanded(child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500))),
                        AnimatedOpacity(
                          duration: Mo.base,
                          opacity: counts ? 1 : 0,
                          child: _Spot(const {'cuentas'}, grow: 3, child: Text('${s.countFor(Sel.list(l.id))}', style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        );
        final main = Container(
          padding: const EdgeInsets.all(Sp.md),
          decoration: BoxDecoration(color: C.s2, borderRadius: BorderRadius.circular(R.md)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(height: 9, margin: const EdgeInsets.only(right: 40, bottom: Sp.md), decoration: BoxDecoration(color: C.muted, borderRadius: BorderRadius.circular(5))),
            for (var i = 0; i < 5; i++) Container(height: 6, margin: EdgeInsets.only(right: i.isEven ? 6 : 26, bottom: Sp.md - 2), decoration: BoxDecoration(color: C.s7, borderRadius: BorderRadius.circular(3))),
          ]),
        );
        return Stack(children: [
          AnimatedPositioned(duration: Mo.panel, curve: Mo.move, top: 0, bottom: 0, width: w, left: left ? 0 : c.maxWidth - w, child: side),
          AnimatedPositioned(duration: Mo.panel, curve: Mo.move, top: 0, bottom: 0, width: c.maxWidth - w - Sp.sm, left: left ? w + Sp.sm : 0, child: main),
        ]);
      }),
    );
  }
}

class _RailPreview extends StatelessWidget {
  const _RailPreview();

  @override
  Widget build(BuildContext context) {
    context.watch<AppState>();
    final all = [Dest.today, Dest.tasks, ...optionalDests.keys];
    final on = all.where(destOn).length;
    return _Stage(
      pad: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: '$on', style: const TextStyle(color: C.text)),
            TextSpan(text: tr(' sections at hand', ' secciones a mano')),
          ]),
          style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.faint, letterSpacing: -.2),
        ),
        const SizedBox(height: Sp.lg),
        Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
          for (final d in all)
            _Spot(
              {d.name},
              r: R.md + 2,
              grow: 2,
              child: AnimatedContainer(
                duration: Mo.base,
                curve: Mo.enter,
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: destOn(d) ? C.s6 : C.s1, borderRadius: BorderRadius.circular(R.md)),
                child: AnimatedScale(
                  duration: Mo.base,
                  scale: destOn(d) ? 1 : .8,
                  child: Icon(destIcons[d]?.$1, size: 20, color: destOn(d) ? C.text : C.ghost),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _TasksPreview extends StatelessWidget {
  const _TasksPreview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final from = addDays(dateOnly(now), -((now.weekday - s.weekStart) % 7));
    final exam = addDays(from, 4);
    Widget task(String t, {bool done = false, String? meta, Color tint = C.blue}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: _Check(done, C.dim)),
            const SizedBox(width: Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: done ? C.dim : C.text, decoration: done ? TextDecoration.lineThrough : null, decorationColor: C.dim)),
                if (meta != null)
                  AnimatedSize(
                    duration: Mo.slow,
                    curve: Mo.enter,
                    alignment: Alignment.topLeft,
                    child: !s.showDetails
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: _Spot(
                              const {'detalles'},
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                _Spot(const {'hora'}, grow: 2, r: R.xs, child: Text(meta, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                                const SizedBox(width: Sp.sm),
                                Container(width: 6, height: 6, decoration: BoxDecoration(color: tint, shape: BoxShape.circle)),
                                const SizedBox(width: Sp.xs + 1),
                                Flexible(child: Text(tr('#class', '#clase'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
                              ]),
                            ),
                          ),
                  ),
              ]),
            ),
          ]),
        );
    return _Stage(
      pad: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        task(tr('Hand in the assignment', 'Entregar la práctica'), meta: fmtMinutes(17 * 60 + 30)),
        task(tr('Review derivatives', 'Repasar derivadas'), meta: fmtMinutes(19 * 60), tint: C.green),
        AnimatedSize(
          duration: Mo.slow,
          curve: Mo.enter,
          alignment: Alignment.topCenter,
          child: s.showCompleted ? _Spot(const {'hechas'}, child: task(tr('Buy bread', 'Comprar pan'), done: true)) : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: Sp.md),
        const SizedBox(height: 1, child: ColoredBox(color: C.line)),
        const SizedBox(height: Sp.md),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          AnimatedSize(
            duration: Mo.slow,
            curve: Mo.enter,
            child: !s.weekNumbers
                ? const SizedBox(height: 28)
                : SizedBox(width: 30, height: 28, child: _Spot(const {'numero'}, grow: 0, child: Center(child: Text(tr('W${isoWeek(addDays(from, 3))}', 'S${isoWeek(addDays(from, 3))}'), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: Fs.xs, color: C.dim, fontWeight: FontWeight.w600))))),
          ),
          Expanded(
            child: _Spot(
              const {'semana'},
              child: Row(children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(children: [
                      Text(DateFormat('EEEEE', Lang.code).format(addDays(from, i)).toUpperCase(), textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: Fs.micro, color: C.dim, fontWeight: FontWeight.w600)),
                      SizedBox(
                        height: 28,
                        child: Center(child: Text('${addDays(from, i).day}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: addDays(from, i) == dateOnly(now) ? C.text : C.faint))),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
        ]),
        SizedBox(
          height: 24,
          child: AnimatedSwitcher(
            duration: Mo.base,
            child: !s.setting('examsInCalendar', true)
                ? const SizedBox.expand()
                : _Spot(
                    const {'examen'},
                    grow: 2,
                    child: Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(horizontal: Sp.sm),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(color: C.violet.withValues(alpha: .16), borderRadius: BorderRadius.circular(R.xs)),
                      child: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Maths exam · ${DateFormat('EEEE', 'en').format(exam)}', 'Examen de Mates · ${DateFormat('EEEE', Lang.code).format(exam)}'), style: const TextStyle(fontSize: Fs.xs, color: C.text2, fontWeight: FontWeight.w500))),
                    ),
                  ),
          ),
        ),
      ]),
    );
  }
}

/// Un día entero en puntos con los avisos que sonarían con lo elegido.
class _RemindPreview extends StatelessWidget {
  const _RemindPreview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    const at = 17 * 60;
    final digest = s.setting('dailyDigest', -1);
    final rows = <(int, String, String)>[
      if (digest >= 0) (digest, tr('Your day: 3 tasks, 1 class', 'Tu día: 3 tareas, 1 clase'), 'resumen'),
      (s.setting('allDayReminder', 9 * 60), tr('Buy bread · all day', 'Comprar pan · todo el día'), 'dia'),
      for (final m in s.defaultReminders)
        if (at - m >= 0) (at - m, m == 0 ? tr('Assignment · now', 'Práctica · ahora') : tr('Assignment · at ${fmtMinutes(at)}', 'Práctica · a las ${fmtMinutes(at)}'), 'tarea'),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return _Stage(
      pad: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text.rich(
          TextSpan(children: [
            TextSpan(text: tr('On a day like this, ', 'En un día así, ')),
            TextSpan(text: tr('${rows.length} ${rows.length == 1 ? 'reminder' : 'reminders'}', '${rows.length} ${rows.length == 1 ? 'aviso' : 'avisos'}'), style: const TextStyle(color: C.text)),
          ]),
          style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.faint, letterSpacing: -.2),
        ),
        const SizedBox(height: Sp.lg),
        SizedBox(
          height: 10,
          child: Row(children: [
            for (var h = 0; h < 24; h++)
              Expanded(
                child: Center(
                  child: AnimatedContainer(
                    duration: Mo.base,
                    width: rows.any((r) => r.$1 ~/ 60 == h) ? 9 : 5,
                    height: rows.any((r) => r.$1 ~/ 60 == h) ? 9 : 5,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: rows.any((r) => r.$1 ~/ 60 == h) ? C.text : C.s7),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: Sp.md),
        for (final (m, t, id) in rows)
          _Spot(
            {id},
            grow: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Sp.sm, vertical: 7),
              child: Row(children: [
                ConstrainedBox(constraints: const BoxConstraints(minWidth: 46), child: Text(fmtMinutes(m), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text, fontFeatures: [ui.FontFeature.tabularFigures()]))),
                const SizedBox(width: Sp.md),
                Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.muted))),
              ]),
            ),
          ),
      ]),
    );
  }
}

class _TiqoPreview extends StatelessWidget {
  const _TiqoPreview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final face = s.setting('mascotChat', false) && s.setting('mascot', true);
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.x2),
      child: Container(
        height: 264,
        color: MediaQuery.sizeOf(context).width < 600 ? M.card : C.bg,
        child: Stack(children: [
          Positioned(left: 0, right: 0, top: 0, height: 130, child: _Spot(const {'portada'}, r: R.x2, grow: -4, child: AiCover(key: ValueKey(aiCoverKind(s)), fadeTop: true))),
          Positioned(
            left: Sp.lg,
            right: Sp.lg,
            bottom: Sp.lg,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AnimatedSize(
                duration: Mo.slow,
                curve: Mo.enter,
                child: face ? const Center(child: Padding(padding: EdgeInsets.only(bottom: Sp.xs), child: _Spot({'cara'}, grow: 2, child: Mascot(size: 48)))) : const SizedBox(width: double.infinity),
              ),
              Text(tr('How can I help?', '¿En qué te ayudo?'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.4, color: C.text)),
              const SizedBox(height: Sp.md + 2),
              Container(
                height: 48,
                padding: const EdgeInsets.only(left: Sp.lg, right: Sp.sm),
                decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(R.x2)),
                child: Row(children: [
                  Expanded(child: Text(tr('Ask or request anything…', 'Pregunta o pide algo…'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint))),
                  Container(width: 32, height: 32, decoration: const BoxDecoration(color: C.primary, shape: BoxShape.circle), child: const Icon(Icons.arrow_upward_rounded, size: 16, color: C.onPrimary)),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _TagsPreview extends StatelessWidget {
  const _TagsPreview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final n = <String, int>{};
    for (final t in s.tasks.values) {
      if (t.deletedAt != null || t.template) continue;
      for (final g in t.tags) {
        n[g] = (n[g] ?? 0) + 1;
      }
    }
    final top = (n.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    return _Stage(
      pad: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(tr('What you tag most', 'Lo que más etiquetas'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
        const SizedBox(height: Sp.md),
        for (final e in top)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Sp.sm - 1),
            child: Row(children: [
              SizedBox(width: 96, child: Text('#${e.key}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.text2, fontWeight: FontWeight.w500))),
              Expanded(child: DotTrack(e.value / top.first.value, color: tagColor(e.key))),
              SizedBox(width: 30, child: Text('${e.value}', textAlign: TextAlign.end, style: const TextStyle(fontSize: Fs.xs, color: C.faint))),
            ]),
          ),
      ]),
    );
  }
}

class _DataPreview extends StatelessWidget {
  const _DataPreview();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final v = context.watch<Vault>();
    final rows = [
      (tr('Tasks', 'Tareas'), s.tasks.values.where((t) => t.deletedAt == null && !t.template).length),
      (tr('Notes', 'Notas'), v.notes.length),
      (tr('Subjects', 'Asignaturas'), v.subjects.length),
      (tr('Focus sessions', 'Sesiones de Focus'), s.sessions.length),
      (tr('Sketches and boards', 'Lienzos y tableros'), v.sketches.length + v.boards.length),
    ];
    final cloud = s.setting<String>('syncMode', '');
    return _Stage(
      pad: const EdgeInsets.all(Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(cloud.isEmpty ? tr('Only on this device', 'Solo en este dispositivo') : tr('Here and in your cloud', 'Aquí y en tu nube'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.2)),
        const SizedBox(height: Sp.md),
        for (final (t, n) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(children: [
              Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.muted, fontWeight: FontWeight.w500))),
              _Tally(n),
            ]),
          ),
      ]),
    );
  }
}
