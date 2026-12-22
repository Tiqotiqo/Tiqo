part of 'study_view.dart';

/// El margen de toda la sección. Portada, pestañas, frases y tarjetas empiezan y acaban en él.
double _sideOf(double width) => width < 600 ? M.side : Sp.xl + 2;

bool _small(BuildContext context) => MediaQuery.sizeOf(context).width < 600;

/// Dentro de una caja todo empieza a la misma distancia del borde, sea lista, gráfica o texto.
double _inset(BuildContext context) => _small(context) ? Sp.lg : Sp.xl;
double _listPad(BuildContext context) => _small(context) ? Sp.xs : Sp.sm;
double _rowPad(BuildContext context) => _inset(context) - _listPad(context);
double _rowR(BuildContext context) => (_small(context) ? M.radius : R.xl) - _listPad(context);
double _gap(BuildContext context) => _small(context) ? Sp.xl : Sp.x2;

Color _tint(Color c, double a, [Color on = C.s4]) => Color.alphaBlend(c.withValues(alpha: a), on);

class _Box extends StatelessWidget {
  const _Box({required this.child, this.padding}) : rows = false;
  _Box.list(List<Widget> children)
      : child = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        padding = null,
        rows = true;
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool rows;

  @override
  Widget build(BuildContext context) => Panel(r: R.xl, color: _small(context) ? null : C.s3, padding: padding ?? EdgeInsets.all(rows ? _listPad(context) : _inset(context)), child: child);
}

/// Una fila de lista: la placa del ratón llega hasta casi el borde y el texto se queda en su línea.
class _Line extends StatelessWidget {
  const _Line({required this.builder, this.onTap, this.v = Sp.sm});
  final Widget Function(bool hover) builder;
  final VoidCallback? onTap;
  final double v;

  @override
  Widget build(BuildContext context) => Hover(onTap: onTap, r: _rowR(context), padding: EdgeInsets.symmetric(horizontal: _rowPad(context), vertical: v), builder: builder);
}

/// Para filas dentro de una caja con relleno: la placa sale por fuera y el contenido no se mueve de su borde.
class _Bleed extends StatelessWidget {
  const _Bleed({required this.builder, required this.onTap, this.v = Sp.sm});
  final Widget Function(bool hover) builder;
  final VoidCallback onTap;
  final double v;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.md,
        scale: .99,
        hoverColor: Colors.transparent,
        builder: (h) => Stack(clipBehavior: Clip.none, children: [
          Positioned(
            left: -Sp.sm,
            right: -Sp.sm,
            top: 0,
            bottom: 0,
            child: AnimatedContainer(duration: Mo.fast, decoration: BoxDecoration(color: h && !touchUI(context) ? C.hover : Colors.transparent, borderRadius: BorderRadius.circular(R.md))),
          ),
          Padding(padding: EdgeInsets.symmetric(vertical: v), child: builder(h)),
        ]),
      );
}

class _Empty extends StatelessWidget {
  const _Empty(this.t);
  final String t;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(vertical: Sp.lg, horizontal: _rowPad(context)),
        child: Text(t, style: const TextStyle(color: C.faint, fontSize: Fs.sm, fontWeight: FontWeight.w500, height: 1.4)),
      );
}

class _Blank extends StatelessWidget {
  const _Blank({required this.icon, required this.title, required this.text, required this.color, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String text;
  final Color color;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => _Box(
        padding: EdgeInsets.symmetric(horizontal: _inset(context), vertical: Sp.x2),
        child: Column(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: _tint(color, .18), borderRadius: BorderRadius.circular(R.lg)),
            child: Icon(icon, size: 24, color: color),
          ),
          const SizedBox(height: Sp.lg),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, letterSpacing: -.2, color: C.text)),
          const SizedBox(height: Sp.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w500, color: C.muted, height: 1.45)),
          ),
          if (action != null) ...[
            const SizedBox(height: Sp.lg),
            Btn(action!, icon: Ic.plus, primary: _small(context), pill: true, onTap: onAction),
          ],
        ]),
      );
}

/// Las pestañas de la asignatura: el primer rótulo nace en el margen, la línea cruza de borde a borde y la marca,
/// del color de la asignatura, viaja de una a otra.
class _Tabs extends StatefulWidget {
  const _Tabs({required this.items, required this.value, required this.color, required this.side, required this.onChanged});
  final List<(String, String)> items;
  final String value;
  final Color color;
  final double side;
  final ValueChanged<String> onChanged;

  @override
  State<_Tabs> createState() => _TabsState();
}

class _TabsState extends State<_Tabs> {
  static const _style = TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, height: 1.25);
  static const _between = Sp.xl;
  final _scroll = ScrollController();
  String? _hot;
  List<double> _w = const [];

  double _left(int i) => _w.take(i).fold<double>(0, (a, b) => a + b + _between);

  @override
  void initState() {
    super.initState();
    _reveal(jump: true);
  }

  @override
  void didUpdateWidget(_Tabs old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _reveal();
  }

  void _reveal({bool jump = false}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        final i = widget.items.indexWhere((e) => e.$1 == widget.value);
        if (!mounted || i < 0 || _w.isEmpty || !_scroll.hasClients) return;
        final p = _scroll.position;
        final to = (_left(i) + _w[i] / 2 + widget.side - p.viewportDimension / 2).clamp(0.0, p.maxScrollExtent);
        if (jump || reduceMotion) {
          _scroll.jumpTo(to);
        } else {
          _scroll.animateTo(to, duration: Mo.panel, curve: Mo.move);
        }
      });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(_style);
    final scaler = MediaQuery.textScalerOf(context);
    _w = [
      for (final (_, l) in widget.items) (TextPainter(text: TextSpan(text: l, style: base), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout()).width.ceilToDouble() + 1,
    ];
    final at = max(0, widget.items.indexWhere((e) => e.$1 == widget.value));
    final h = touchUI(context) ? 48.0 : 44.0;
    return SizedBox(
      height: h,
      child: Stack(children: [
        Positioned(left: widget.side, right: widget.side, bottom: 0, child: const ColoredBox(key: ValueKey('tabs-line'), color: C.line, child: SizedBox(height: 1))),
        Positioned.fill(
          child: EdgeFade(
            horizontal: true,
            top: 32,
            bottom: 40,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: widget.side),
              child: Stack(children: [
                Row(children: [
                  for (final (i, (k, l)) in widget.items.indexed)
                    Semantics(
                      button: true,
                      selected: k == widget.value,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        onEnter: (_) => setState(() => _hot = k),
                        onExit: (_) => setState(() => _hot = null),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            haptic();
                            widget.onChanged(k);
                          },
                          child: Container(
                            height: h,
                            width: _w[i] + (i == widget.items.length - 1 ? 0 : _between),
                            alignment: Alignment.centerLeft,
                            child: AnimatedDefaultTextStyle(
                              duration: Mo.base,
                              style: base.copyWith(color: k == widget.value ? C.text : (_hot == k ? C.text2 : C.faint)),
                              child: Text(l, maxLines: 1, softWrap: false),
                            ),
                          ),
                        ),
                      ),
                    ),
                ]),
                AnimatedPositioned(
                  duration: reduceMotion ? Duration.zero : Mo.panel,
                  curve: Mo.settle,
                  left: _left(at),
                  width: _w[at],
                  bottom: 0,
                  height: 3,
                  child: DecoratedBox(decoration: BoxDecoration(color: widget.color, borderRadius: const BorderRadius.vertical(top: Radius.circular(3)))),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Filtros dentro de una pestaña. Siempre con fondo: así el primero también cae en el borde cuando no está elegido.
class _Filters extends StatelessWidget {
  const _Filters(this.items, {this.color});
  final List<_Filter> items;
  final Color? color;

  @override
  Widget build(BuildContext context) => EdgeFade(
        horizontal: true,
        top: 24,
        bottom: 32,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [for (final (i, f) in items.indexed) ...[if (i > 0) const SizedBox(width: Sp.xs + 2), _face(context, f)]]),
        ),
      );

  Widget _face(BuildContext context, _Filter f) => Hover(
        onTap: f.onTap,
        r: R.pill,
        scale: .97,
        color: f.on ? (color == null ? C.picked : _tint(color!, .3)) : (_small(context) ? M.card : C.s4),
        padding: const EdgeInsets.symmetric(horizontal: Sp.md + 2),
        builder: (h) => SizedBox(
          height: touchUI(context) ? 40 : 32,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(f.label, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, height: 1.25, color: f.on || h ? C.text : C.muted)),
            if (f.count != null) ...[
              const SizedBox(width: Sp.xs + 2),
              Text('${f.count}', style: TextStyle(fontFeatures: const [FontFeature.tabularFigures()], fontSize: Fs.xs, fontWeight: FontWeight.w600, height: 1.25, color: f.on ? C.text2 : C.dim)),
            ],
          ]),
        ),
      );
}

class _Filter {
  const _Filter(this.label, {required this.on, required this.onTap, this.count});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final int? count;
}

/// «Estudiar ahora»: lo que más conviene, por qué y un solo botón. Debajo, dos alternativas por si no apetece.
class _StudyNow extends StatelessWidget {
  const _StudyNow({required this.picks, required this.onOpen});
  final ValueChanged<Subject> onOpen;
  final List<StudyPick> picks;

  static void go(StudyPick p) {
    haptic(true);
    if (p.kind == StudyKind.cards) return StudyCards.start(p.subject);
    openStudy(p.subject!, topic: p.topic);
  }

  static String title(StudyPick p) => switch (p.kind) {
        StudyKind.cards => p.cards == 1 ? tr('1 card', '1 tarjeta') : tr('${p.cards} cards', '${p.cards} tarjetas'),
        StudyKind.topic => p.topic!.name,
        StudyKind.focus => p.subject!.name,
      };

  @override
  Widget build(BuildContext context) {
    final p = picks.first;
    final c = p.subject == null ? C.text2 : Color(p.subject!.color);
    final rest = <StudyPick>[];
    for (final x in picks.skip(1)) {
      if (rest.length == 2) break;
      if (x.kind == StudyKind.focus) continue;
      if (rest.any((o) => o.subject == x.subject && o.kind == x.kind)) continue;
      rest.add(x);
    }
    final from = switch (p.kind) { StudyKind.cards => p.subject?.name ?? tr('Review', 'Repaso'), StudyKind.topic => p.subject!.name, StudyKind.focus => tr('Focus session', 'Sesión de estudio') };
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 600;
      final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(from, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: Color.lerp(c, C.text, .35))),
        const SizedBox(height: 2),
        Text(title(p), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.x2, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -.6, color: C.text)),
        const SizedBox(height: Sp.xs),
        Text(p.why, style: const TextStyle(fontSize: Fs.md, height: 1.4, fontWeight: FontWeight.w500, color: C.text2)),
      ]);
      final btn = Btn(tr('Study now', 'Estudiar ahora'), icon: IcF.play, primary: true, pill: true, onTap: () => go(p));
      final icon = p.subject == null
          ? Container(width: 52, height: 52, decoration: BoxDecoration(color: C.s6, borderRadius: BorderRadius.circular(52 * .3)), child: const Icon(Ic.cards, size: 26, color: C.text2))
          : _IconBadge(p.subject!, size: 52);
      final others = rest.isEmpty
          ? null
          : Wrap(spacing: Sp.sm, runSpacing: Sp.sm, crossAxisAlignment: WrapCrossAlignment.center, children: [
              for (final x in rest)
                Hover(
                  onTap: () => go(x),
                  r: R.pill,
                  scale: .97,
                  color: const Color(0x33000000),
                  padding: const EdgeInsets.symmetric(horizontal: Sp.md),
                  builder: (h) => SizedBox(
                    height: touchUI(context) ? 40 : 32,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(x.kind == StudyKind.cards ? Ic.cards : subjectIcon(x.subject!), size: 15, color: x.subject == null ? C.muted : Color(x.subject!.color)),
                      const SizedBox(width: Sp.sm),
                      Flexible(child: Text(title(x), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, height: 1.25, fontWeight: FontWeight.w600, color: h ? C.text : C.text2))),
                    ]),
                  ),
                ),
            ]);
      return ClipRRect(
        key: const ValueKey('study-now'),
        borderRadius: BorderRadius.circular(_small(context) ? M.radius : R.xl),
        child: ColoredBox(
          color: _tint(c, .13, C.s3),
          child: Stack(children: [
            // La misma trama de puntos de la portada, saliendo por la esquina.
            Positioned(
              right: 0,
              top: 0,
              bottom: 0,
              width: min(box.maxWidth * .6, 520),
              child: IgnorePointer(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black38], stops: [.1, 1]).createShader(r),
                  child: RepaintBoundary(child: CustomPaint(painter: _CoverPainter(c, 2, p.key.hashCode, ground: false))),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(_inset(context)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: wide ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
                  Expanded(
                    child: MouseRegion(
                      cursor: p.subject == null ? MouseCursor.defer : SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: p.subject == null ? null : () => onOpen(p.subject!),
                        child: Row(crossAxisAlignment: wide ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [icon, const SizedBox(width: Sp.lg), Expanded(child: text)]),
                      ),
                    ),
                  ),
                  if (wide) ...[const SizedBox(width: Sp.xl), btn],
                ]),
                if (!wide) ...[const SizedBox(height: Sp.lg), btn],
                if (others != null) ...[SizedBox(height: wide ? Sp.lg : Sp.sm), others],
              ]),
            ),
          ]),
        ),
      );
    });
  }
}
