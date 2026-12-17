part of 'home_view.dart';

// Inicio con el lenguaje de Tiqotiqo (diseño.md 1.35, 1.37, L1, L5, L6).
// Arriba, el momento con su nombre y un cielo de puntos que cambia con la hora; debajo, apuntar,
// lo siguiente que toca (la única acción blanca), lo último que tocaste tal y como se ve en su sitio,
// y los próximos catorce días en puntos. Nada de tarjetas de resumen en cuadrícula.

/// El nombre del momento: lo que es esta parte del día para ti, no un «buenas tardes».
String momentName(DateTime now, {required int open, required int? examIn}) {
  if (examIn != null && examIn <= 3) return tr('Final stretch', 'Recta final');
  final h = now.hour;
  final busy = open > 0;
  if (h < 6) return tr('Late night', 'Madrugada');
  if (h < 9) return tr('Early start', 'Mañana temprana');
  if (h < 13) return busy ? tr('Focus morning', 'Mañana de foco') : tr('Calm morning', 'Mañana tranquila');
  if (h < 16) return tr('Midday', 'Mediodía');
  if (h < 21) return busy ? tr('Focus afternoon', 'Tarde de foco') : tr('Calm afternoon', 'Tarde tranquila');
  return busy ? tr('One last push', 'Último empujón') : tr('Quiet night', 'Noche tranquila');
}

/// Lo que viene con fecha: exámenes de las asignaturas y cuentas atrás.
List<({String title, DateTime date, Color color, bool exam})> _comingDates(AppState s, DateTime today, {int days = 60}) {
  final out = <({String title, DateTime date, Color color, bool exam})>[];
  for (final sub in Vault.instance.subjects.values) {
    for (final e in sub.exams) {
      final d = dateOnly(e.date);
      if (d.isBefore(today) || calDays(today, d) > days || e.grade != null) continue;
      out.add((title: tr('${sub.name} ${Exam.label(e.kind).toLowerCase()}', '${Exam.label(e.kind)} de ${sub.name}'), date: d, color: Color(sub.color), exam: true));
    }
  }
  for (final c in s.countdowns.values) {
    final d = c.nextDate(today);
    if (d.isBefore(today) || calDays(today, d) > days) continue;
    out.add((title: c.title, date: d, color: Color(c.color), exam: false));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// Completa una tarea de Inicio igual que en las listas: tras la animación, con ánimo de Tiqo y deshacer.
void _completeFromHome(BuildContext context, Task task) {
  final s = AppState.instance;
  s.complete(task);
  MascotCheer.fire();
  if (!context.mounted) return;
  final next = task.isOpen && task.recurrence != null && task.due != null;
  toast(context, next ? tr('Done. Next: ${fmtDue(task, DateTime.now())}', 'Hecha. Siguiente: ${fmtDue(task, DateTime.now())}') : tr('Task completed', 'Tarea completada'), undo: true);
}

List<Task> _dueOn(AppState s, DateTime d) => [
      for (final t in s.tasks.values)
        if (!t.inTrash && !t.isNote && !t.template && t.due != null && dateOnly(t.due!) == d) t,
    ];

class _HomeNow extends StatelessWidget {
  const _HomeNow({this.onMenu, this.scroll});
  final VoidCallback? onMenu;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    context.watch<Vault>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final todays = _dueOn(s, today);
    final overdue = [
      for (final t in s.tasks.values)
        if (t.isOpen && !t.isNote && !t.template && t.due != null && dateOnly(t.due!).isBefore(today)) t,
    ];
    final open = todays.where((t) => t.isOpen).toList();
    final dates = _comingDates(s, today);
    final exam = dates.where((d) => d.exam).firstOrNull;
    final examIn = exam == null ? null : calDays(today, exam.date);

    final line = [
      if (open.isNotEmpty) open.length == 1 ? tr('1 for today', '1 para hoy') : tr('${open.length} for today', '${open.length} para hoy'),
      if (open.isEmpty && todays.isNotEmpty) tr('today is done', 'hoy está hecho'),
      if (overdue.isNotEmpty) overdue.length == 1 ? tr('1 overdue', '1 vencida') : tr('${overdue.length} overdue', '${overdue.length} vencidas'),
      if (exam != null) examIn == 0 ? tr('${exam.title} today', '${exam.title} hoy') : (examIn == 1 ? tr('${exam.title} tomorrow', '${exam.title} mañana') : tr('${exam.title} in $examIn days', '${exam.title} en $examIn días')),
    ];

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 760;
      final side = wide ? 40.0 : Sp.lg;
      return SingleChildScrollView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(side, Sp.lg, side, Sp.x3 + Sp.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _NowBar(onMenu: onMenu),
              const SizedBox(height: Sp.md),
              Entrance(
                offset: 14,
                child: _Moment(
                  name: momentName(now, open: open.length + overdue.length, examIn: examIn),
                  date: toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(now)),
                  line: line.isEmpty ? tr('Nothing pending. A good moment to get ahead.', 'Nada pendiente. Buen momento para adelantar.') : line.join(' · '),
                  wide: wide,
                ),
              ),
              const SizedBox(height: Sp.xl),
              if (s.setting('homeQuickAdd', true)) Entrance(
                delay: const Duration(milliseconds: 60),
                offset: 14,
                child: QuickAdd(sel: const Sel.smart(SmartList.inbox), hint: tr('Jot something down: "Call Ana tomorrow 5pm #work"', 'Apunta algo: «Llamar a Ana mañana 17:00 #trabajo»')),
              ),
              const SizedBox(height: Sp.md),
              const _Shortcuts(),
              const SizedBox(height: Sp.x3),
              if (s.setting('homeNow', true)) ...[_Section(title: tr('Now', 'Ahora'), meta: todays.isEmpty ? null : tr('${todays.length - open.length} of ${todays.length} done today', '${todays.length - open.length} de ${todays.length} hechas hoy'), action: (tr('Today', 'Hoy'), () => Nav.instance.go(Dest.today))),
              Entrance(delay: const Duration(milliseconds: 120), offset: 16, child: _Next(tasks: [...overdue, ...open]))],
              if (s.setting('homeRecent', true)) const _Recent(),
              if (s.setting('homeComing', true)) ...[const SizedBox(height: Sp.x3),
              _Section(title: tr('Coming up', 'Lo que viene'), meta: tr('next two weeks', 'próximas dos semanas'), action: (tr('Calendar', 'Calendario'), () => Nav.instance.go(Dest.calendar))),
              Entrance(delay: const Duration(milliseconds: 220), offset: 16, child: _Fortnight(today: today, dates: dates))],
            ]),
          ),
        ),
      );
    });
  }
}

/// La barra de arriba: solo el menú, buscar y las opciones. El título lo pone el momento.
class _NowBar extends StatelessWidget {
  const _NowBar({this.onMenu});
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 36,
        child: Row(children: [
          if (onMenu != null) MenuDots(onTap: onMenu),
          const Spacer(),
          SizedBox(width: (MediaQuery.sizeOf(context).width * .3).clamp(160.0, 220.0), child: _SearchPill()),
          const SizedBox(width: Sp.sm),
          const _Options(),
        ]),
      );
}

/// Cabecera del momento: el nombre grande a la izquierda y el cielo de puntos a la derecha, donde no hay texto.
class _Moment extends StatelessWidget {
  const _Moment({required this.name, required this.date, required this.line, required this.wide});
  final String name, date, line;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final h = wide ? 248.0 : 208.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.xl),
      child: SizedBox(
        height: h,
        child: Stack(fit: StackFit.expand, children: [
          const ColoredBox(color: C.s1),
          // Con foto propia, la foto ocupa la derecha y se funde hacia el texto; sin ella, el cielo de puntos.
          if (_photo() case final img?) ...[
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: wide ? 640 : 300,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(colors: [Colors.transparent, Colors.black], stops: [0, .55]).createShader(r),
                blendMode: BlendMode.dstIn,
                child: Image.memory(img, fit: BoxFit.cover, gaplessPlayback: true),
              ),
            ),
          ] else
            const _Sky(),
          // Clic derecho sobre la cabecera: poner o cambiar la foto.
          Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.translucent, onSecondaryTap: pickMomentPhoto)),
          Padding(
            padding: EdgeInsets.fromLTRB(wide ? 32 : Sp.xl, Sp.xl, Sp.xl, wide ? 28 : Sp.xl),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
              Text(date, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)),
              const SizedBox(height: Sp.xs),
              FitText(name, minScale: .6, style: TextStyle(fontSize: wide ? 48 : Fs.x3 + 4, fontWeight: FontWeight.w700, letterSpacing: wide ? -1.8 : -1.2, height: 1.05, color: C.text)),
              const SizedBox(height: Sp.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.muted, height: 1.35)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

(String, Uint8List?)? _photoMemo;

/// La foto de la cabecera, decodificada una sola vez (si no, la imagen se recargaría en cada repintado).
Uint8List? _photo() {
  final b = Vault.instance.blob(momentPhotoKey);
  if (b == null) return null;
  if (_photoMemo?.$1 != b) {
    Uint8List? bytes;
    try {
      bytes = base64Decode(b);
    } catch (_) {}
    _photoMemo = (b, bytes);
  }
  return _photoMemo!.$2;
}

/// El cielo del momento en puntos (la firma de Tiqotiqo, L5). Un sol (o una luna) cuya altura sigue la hora,
/// dibujado con un tramado ordenado; de noche, estrellas sueltas. Se apaga hacia la izquierda, donde va el
/// texto, y los puntos cercanos al ratón se encienden un poco.
class _Sky extends StatefulWidget {
  const _Sky();

  @override
  State<_Sky> createState() => _SkyState();
}

class _SkyState extends State<_Sky> with SingleTickerProviderStateMixin {
  late final _t = AnimationController(vsync: this, duration: const Duration(seconds: 14));
  final _mouse = ValueNotifier<Offset?>(null);

  @override
  void initState() {
    super.initState();
    // Igual que el campo ASCII: los tests lo apagan para poder esperar a que todo pare.
    if (!reduceMotion && AsciiMotion.enabled) _t.repeat();
  }

  @override
  void dispose() {
    _t.dispose();
    _mouse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        opaque: false,
        onHover: (e) => _mouse.value = e.localPosition,
        onExit: (_) => _mouse.value = null,
        child: RepaintBoundary(
          child: CustomPaint(painter: _SkyPainter(DateTime.now(), _t, _mouse), child: const SizedBox.expand()),
        ),
      );
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(this.now, this.t, this.mouse) : super(repaint: Listenable.merge([t, mouse]));
  final DateTime now;
  final Animation<double> t;
  final ValueNotifier<Offset?> mouse;

  static const _bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
  static const _gap = 9.0;

  double _hash(int x, int y) {
    var h = x * 374761393 + y * 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    return ((h ^ (h >> 16)) & 0xFFFF) / 0xFFFF;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hour = now.hour + now.minute / 60;
    final day = hour >= 6.5 && hour < 20.5;
    // El astro recorre un arco de izquierda a derecha por la mitad derecha de la cabecera.
    final k = day ? ((hour - 6.5) / 14).clamp(0.0, 1.0) : (((hour + 24 - 20.5) % 24) / 10).clamp(0.0, 1.0);
    final sun = Offset(size.width * (.52 + .4 * k), size.height * (.86 - .62 * sin(k * pi)));
    final reach = size.height * (day ? .95 : .7);
    final phase = t.value * pi * 2;
    final m = mouse.value;
    final dot = Paint();
    final cols = (size.width / _gap).ceil(), rows = (size.height / _gap).ceil();
    for (var i = 0; i < cols; i++) {
      final x = i * _gap + _gap / 2;
      // Nada detrás del texto: el campo empieza a encenderse pasada la mitad.
      final fade = ((x / size.width - .38) / .3).clamp(0.0, 1.0);
      if (fade <= 0) continue;
      for (var j = 0; j < rows; j++) {
        final y = j * _gap + _gap / 2;
        final d = (Offset(x, y) - sun).distance / reach;
        var v = max(0.0, 1 - d);
        v = day ? v * v : v * v * v * 1.4;
        // Horizonte: una banda suave abajo.
        v += max(0.0, (y / size.height - .72) / .28) * (day ? .35 : .18);
        // Respira despacio, cada punto con su desfase.
        v *= .88 + .12 * sin(phase + _hash(i, j) * 6.28);
        if (!day && _hash(i * 3, j * 7) > .97) v = max(v, .55 + .45 * _hash(j, i));
        if (m != null) {
          final near = 1 - ((Offset(x, y) - m).distance / 70);
          if (near > 0) v += near * near * .5;
        }
        v *= fade;
        final threshold = (_bayer[(j % 4) * 4 + i % 4] + .5) / 16;
        if (v <= threshold * .9) continue;
        dot.color = C.text.withValues(alpha: (.08 + .5 * v).clamp(0.0, .62));
        canvas.drawCircle(Offset(x, y), .9 + .5 * v, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) => old.now.hour != now.hour;
}

/// Tres o cuatro atajos en fichas, debajo de la caja de apuntar (1.35).
class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, VoidCallback)>[
      (Ic.timer, tr('Focus', 'Concentrarme'), () => Nav.instance.go(Dest.focus)),
      (Ic.fileText, tr('New note', 'Nueva nota'), () {
        Nav.instance.go(Dest.notes);
        NoteNav.instance.openNote(Vault.instance.newNote().id);
      }),
      (Ic.sparkle, tr('Ask Tiqo', 'Pídeselo a Tiqo'), () => askTiqo(context)),
      if (Vault.instance.subjects.isNotEmpty) (Ic.student, tr('Study', 'Estudiar'), () => Nav.instance.go(Dest.study)),
    ];
    return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
      for (final (icon, label, onTap) in items) Btn(label, icon: icon, dense: true, pill: true, onTap: onTap),
    ]);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.meta, this.action});
  final String title;
  final String? meta;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Sp.md),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          // Título y texto gris ocupan lo que sobra (el gris se corta antes); el botón va pegado a la derecha.
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Flexible(flex: 3, child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text))),
              if (meta != null) ...[
                const SizedBox(width: Sp.md),
                Flexible(flex: 2, child: Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(meta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)))),
              ],
            ]),
          ),
          if (action != null) Btn(action!.$1, dense: true, ghost: true, onTap: action!.$2),
        ]),
      );
}

/// Lo siguiente que toca: una sola fila grande con la única acción blanca de la pantalla, y debajo las dos
/// que vienen después, en pequeño. Si no queda nada, lo dice Tiqo.
class _Next extends StatefulWidget {
  const _Next({required this.tasks});
  final List<Task> tasks;

  @override
  State<_Next> createState() => _NextState();
}

class _NextState extends State<_Next> {
  /// La tarea principal que se acaba de marcar: se tacha y se apaga antes de irse.
  String? _doneId;

  void _done(Task t) {
    if (_doneId != null) return;
    haptic(true);
    final reduce = AppState.instance.reduceMotion;
    setState(() => _doneId = t.id);
    Future.delayed(Duration(milliseconds: reduce ? 0 : 520), () {
      if (!mounted) return;
      _completeFromHome(context, t);
      setState(() => _doneId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tasks = widget.tasks;
    final list = [...tasks]..sort((a, b) {
        final at = a.due!, bt = b.due!;
        final d = dateOnly(at).compareTo(dateOnly(bt));
        if (d != 0) return d;
        if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
        final c = at.compareTo(bt);
        return c != 0 ? c : b.priority.index.compareTo(a.priority.index);
      });
    if (list.isEmpty) {
      return Panel(
        r: R.xl,
        color: C.s2,
        padding: const EdgeInsets.all(Sp.xl),
        child: Row(children: [
          if (mascotOn) ...[const Mascot(mood: TiqoMood.happy, size: 64), const SizedBox(width: Sp.lg)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Nothing left for today', 'No queda nada para hoy'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text)),
              const SizedBox(height: 2),
              Text(tr('Write above whatever comes next, or rest: you earned it.', 'Apunta arriba lo siguiente, o descansa: te lo has ganado.'), style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
            ]),
          ),
        ]),
      );
    }
    final t = list.first;
    final done = _doneId == t.id;
    final today = dateOnly(DateTime.now());
    // El panel deja 8 px menos de margen y cada fila los recupera con su relleno: así el texto queda en su sitio
    // y el gris al pasar el ratón tiene aire alrededor en vez de pegarse a la primera letra.
    const pad = Sp.xl - Sp.sm;
    return Panel(
      r: R.xl,
      color: C.s2,
      padding: const EdgeInsets.fromLTRB(pad, pad, pad, Sp.md),
      child: AnimatedSize(
        duration: Mo.panel,
        curve: Mo.move,
        alignment: Alignment.topCenter,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Al marcar la principal, la siguiente sube a su sitio: la vieja se va hacia arriba y la nueva entra desde abajo.
        AnimatedSwitcher(
          duration: Mo.panel,
          switchInCurve: Mo.enter,
          switchOutCurve: Mo.exit,
          layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topLeft, children: [...prev, if (cur != null) cur]),
          // Una detrás de otra, sin que se monten: la vieja se apaga en la primera mitad y la nueva entra en la segunda.
          transitionBuilder: (child, a) {
            final incoming = child.key == ValueKey(t.id);
            final fade = CurvedAnimation(parent: a, curve: incoming ? const Interval(.45, 1) : const Interval(.5, 1));
            return ClipRect(
              child: FadeTransition(
                opacity: fade,
                child: SlideTransition(position: Tween(begin: Offset(0, incoming ? .22 : -.22), end: Offset.zero).animate(fade), child: child),
              ),
            );
          },
          child: KeyedSubtree(
            key: ValueKey(t.id),
            child: LayoutBuilder(builder: (context, c) {
          final title = Hover(
            onTap: () => openTask(context, t),
            r: R.md,
            padding: const EdgeInsets.all(Sp.sm),
            builder: (_) => AnimatedOpacity(
              duration: Mo.slow,
              curve: Mo.enter,
              opacity: done ? .45 : 1,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, letterSpacing: -.6, height: 1.2, color: C.text)),
                const SizedBox(height: Sp.sm),
                _TaskMeta(task: t, today: today, big: true),
              ]),
            ),
          );
          final actions = Row(mainAxisSize: MainAxisSize.min, children: [
            Btn(done ? tr('Done!', '¡Hecha!') : tr('Done', 'Hecha'), icon: Ic.check, pill: true, onTap: () => _done(t)),
            const SizedBox(width: Sp.sm),
            Btn(tr('Focus on it', 'Concentrarme'), icon: Ic.play, primary: true, pill: true, onTap: () {
              context.read<FocusController>().setTask(t.id);
              Nav.instance.go(Dest.focus);
            }),
          ]);
          if (c.maxWidth < 560) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(height: Sp.sm), Padding(padding: const EdgeInsets.only(left: Sp.sm), child: actions)]);
          }
          return Row(children: [Expanded(child: title), const SizedBox(width: Sp.lg), Padding(padding: const EdgeInsets.only(right: Sp.sm), child: actions)]);
            }),
          ),
        ),
        if (list.length > 1) ...[
          const SizedBox(height: Sp.md),
          Padding(padding: const EdgeInsets.symmetric(horizontal: Sp.sm), child: Container(height: 1, color: C.line)),
          const SizedBox(height: Sp.sm),
          for (final n in list.skip(1).take(4)) _NowRow(key: ValueKey(n.id), task: n, today: today),
          if (list.length > 5)
            Hover(
              onTap: () => Nav.instance.go(Dest.today),
              r: R.sm,
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: Sp.sm),
              builder: (_) => Text(tr('and ${list.length - 5} more in Today', 'y ${list.length - 5} más en Hoy'), style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
            ),
        ],
      ]),
      ),
    );
  }
}

/// Una tarea de la lista de Ahora: círculo que se marca (y enseña el ✓ al pasar), título y, a la derecha, lo
/// que tiene dentro (subtareas, checklist, notas, repetición) y la hora o la fecha.
class _NowRow extends StatefulWidget {
  const _NowRow({super.key, required this.task, required this.today});
  final Task task;
  final DateTime today;

  @override
  State<_NowRow> createState() => _NowRowState();
}

class _NowRowState extends State<_NowRow> {
  bool _hc = false;

  /// Marcada: el círculo se llena con un pequeño rebote y el título se tacha.
  bool _pending = false;

  /// Saliendo: la fila se apaga, se desliza un poco y se cierra; las de abajo suben.
  bool _leaving = false;

  // Los mismos tiempos que una tarea en cualquier lista (task_tile.dart).
  void _check() {
    if (_pending) return;
    haptic(true);
    final task = widget.task;
    final reduce = AppState.instance.reduceMotion;
    setState(() => _pending = true);
    if (!reduce) {
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted && _pending) setState(() => _leaving = true);
      });
    }
    Future.delayed(Duration(milliseconds: reduce ? 0 : 560), () {
      if (!mounted) return;
      _completeFromHome(context, task);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final row = _row(t);
    return ClipRect(
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 240),
        curve: Mo.enter,
        alignment: Alignment.topCenter,
        heightFactor: _leaving ? 0 : 1,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 180),
          opacity: _leaving ? 0 : 1,
          child: AnimatedSlide(duration: const Duration(milliseconds: 240), curve: Mo.enter, offset: _leaving ? const Offset(.03, 0) : Offset.zero, child: row),
        ),
      ),
    );
  }

  Widget _row(Task t) {
    final on = _pending || _hc;
    return Hover(
      onTap: () => openTask(context, t),
      r: R.sm,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: Sp.sm),
      builder: (_) => Row(children: [
        Semantics(
          button: true,
          label: tr('Complete', 'Completar'),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hc = true),
            onExit: (_) => setState(() => _hc = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _check,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: _pending ? 1 : 0),
                  duration: const Duration(milliseconds: 320),
                  curve: Mo.enter,
                  builder: (_, v, child) => Transform.scale(scale: _pending ? 1 + sin(v * pi) * .22 : 1, child: child),
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _pending ? C.text : (_hc ? C.s6 : null), border: Border.all(color: _pending ? C.text : (_hc ? C.text2 : C.muted), width: 1.5)),
                    child: on ? Icon(Ic.check, size: 11, color: _pending ? C.s2 : C.text) : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          flex: 3,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _Strike(
              on: _pending,
              child: AnimatedDefaultTextStyle(
                duration: Mo.base,
                style: DefaultTextStyle.of(context).style.copyWith(fontSize: Fs.md, fontWeight: FontWeight.w600, color: _pending ? C.faint : C.text2),
                child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
        ),
        const SizedBox(width: Sp.md),
        Expanded(flex: 2, child: Align(alignment: Alignment.centerRight, child: _TaskMeta(task: t, today: widget.today))),
      ]),
    );
  }
}

/// Una raya que cruza el texto de izquierda a derecha al marcarlo, en vez de un tachado que aparece de golpe.
class _Strike extends StatelessWidget {
  const _Strike({required this.on, required this.child});
  final bool on;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: on ? 1 : 0),
        duration: AppState.instance.reduceMotion ? Duration.zero : const Duration(milliseconds: 280),
        curve: Mo.enter,
        builder: (_, v, child) => CustomPaint(foregroundPainter: v == 0 ? null : _StrikePainter(v), child: child),
        child: child,
      );
}

class _StrikePainter extends CustomPainter {
  _StrikePainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2 + 1;
    canvas.drawLine(Offset(0, y), Offset(size.width * v, y), Paint()
      ..color = C.muted
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_StrikePainter o) => o.v != v;
}

/// Lo que dice una tarea sin abrirla, siempre en el mismo orden: lista, subtareas o checklist, notas, si se
/// repite, y cuándo. Iconos en gris; el color solo en el punto de la lista y en lo vencido.
class _TaskMeta extends StatelessWidget {
  const _TaskMeta({required this.task, required this.today, this.big = false});
  final Task task;
  final DateTime today;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final t = task;
    final subs = s.subtasksOf(t.id).where((x) => !x.inTrash).toList();
    final checks = t.checklist;
    final total = subs.length + checks.length;
    final done = subs.where((x) => x.isDone).length + checks.where((x) => x.done).length;
    final late = t.due != null && dateOnly(t.due!).isBefore(today);
    final list = s.listOf(t);
    final when = t.due == null
        ? null
        : late
            ? (big ? tr('overdue since ${DateFormat('d MMM', Lang.code).format(t.due!)}', 'vencida desde el ${DateFormat('d MMM', Lang.code).format(t.due!)}') : DateFormat('d MMM', Lang.code).format(t.due!))
            : (t.hasTime ? (big ? tr('today at ${fmtTime(t.due!)}', 'hoy a las ${fmtTime(t.due!)}') : fmtTime(t.due!)) : tr('today', 'hoy'));
    final st = TextStyle(fontSize: big ? Fs.sm : Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: const [ui.FontFeature.tabularFigures()]);
    final size = big ? 15.0 : 13.0;
    final bits = <Widget>[
      if (big && list != null)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: list.colorValue, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 180), child: Text(list.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: st.copyWith(color: C.muted))),
        ]),
      if (total > 0)
        Tooltip(
          message: subs.isNotEmpty ? tr('Subtasks', 'Subtareas') : tr('Checklist', 'Checklist'),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(subs.isNotEmpty ? Ic.gitBranch : Ic.listChecks, size: size, color: C.faint), const SizedBox(width: 4), Text('$done/$total', style: st)]),
        ),
      if (t.notes.trim().isNotEmpty) Tooltip(message: tr('Has notes', 'Tiene notas'), child: Icon(Ic.alignLeft, size: size, color: C.faint)),
      if (t.recurrence != null) Tooltip(message: tr('Repeats', 'Se repite'), child: Icon(Ic.repeat, size: size, color: C.faint)),
      if (when != null) Text(when, style: st.copyWith(color: late ? C.amber : (big ? C.muted : C.faint))),
    ];
    // En estrecho baja de línea en vez de salirse.
    return Wrap(spacing: big ? Sp.md : Sp.sm + 2, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, alignment: big ? WrapAlignment.start : WrapAlignment.end, children: bits);
  }
}

/// Lo último que tocaste, con la misma cara que tiene en su sitio: una nota como en Bóveda, un tablero
/// como en Tablero. Así Inicio no inventa un tercer estilo.
class _Recent extends StatelessWidget {
  const _Recent();

  @override
  Widget build(BuildContext context) {
    final v = Vault.instance;
    final items = <(DateTime, Widget)>[
      for (final n in v.notes.values) (n.updated, NoteCard(note: n)),
      for (final b in v.boards.values) (b.updated, _RecentBoard(board: b)),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Sp.x3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Section(title: tr('Pick up where you left off', 'Sigue donde lo dejaste'), action: (tr('Vault', 'Bóveda'), () => Nav.instance.go(Dest.notes))),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 560 ? 3 : 2);
          final shown = items.take(cols).toList();
          return SizedBox(
            height: 196,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < cols; i++) ...[
                if (i > 0) const SizedBox(width: Sp.md),
                Expanded(child: i < shown.length ? Entrance(delay: Duration(milliseconds: 160 + i * 50), offset: 16, child: shown[i].$2) : const SizedBox()),
              ],
            ]),
          );
        }),
      ]),
    );
  }
}

class _RecentBoard extends StatelessWidget {
  const _RecentBoard({required this.board});
  final Board board;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: () {
          BoardNav.open = board.id;
          Nav.instance.go(Dest.board);
        },
        r: R.lg,
        color: C.s3,
        hoverColor: C.hover,
        padding: const EdgeInsets.all(Sp.sm),
        builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(R.md),
              child: CustomPaint(painter: BoardPreview(board.nodes, board.edges), child: const SizedBox.expand()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.md, Sp.xs, Sp.xs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(board.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: kText)),
              const SizedBox(height: 4),
              Text(
                board.nodes.length == 1 ? tr('Board · 1 card', 'Tablero · 1 tarjeta') : tr('Board · ${board.nodes.length} cards', 'Tablero · ${board.nodes.length} tarjetas'),
                style: const TextStyle(fontSize: Fs.xs, color: kFaint),
              ),
            ]),
          ),
        ]),
      );
}

/// Las dos próximas semanas en puntos: cada día es una columna; cada tarea, un punto gris (hueco si sigue
/// pendiente, lleno si está hecha); cada evento, un punto de su color; un examen o una fecha marcada, un
/// aro. Debajo, las fechas que importan dichas en una línea. Tocar un día abre su carta.
class _Fortnight extends StatelessWidget {
  const _Fortnight({required this.today, required this.dates});
  final DateTime today;
  final List<({String title, DateTime date, Color color, bool exam})> dates;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final days = [for (var i = 0; i < 14; i++) addDays(today, i)];
    return Panel(
      r: R.xl,
      color: C.s2,
      padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.lg, Sp.lg, Sp.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final d in days)
            Expanded(
              child: _DayDots(
                day: d,
                today: today,
                tasks: _dueOn(s, d),
                events: s.eventsOn(d),
                marks: [for (final x in dates) if (x.date == d) x.color],
              ),
            ),
        ]),
        if (dates.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          Container(height: 1, color: C.line),
          const SizedBox(height: Sp.md),
          Wrap(spacing: Sp.xl, runSpacing: Sp.sm, children: [
            for (final x in dates.take(4))
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: x.color, width: 2))),
                const SizedBox(width: Sp.sm),
                Text(x.title, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
                const SizedBox(width: 6),
                Text(() {
                  final n = calDays(today, x.date);
                  return n == 0 ? tr('today', 'hoy') : (n == 1 ? tr('tomorrow', 'mañana') : tr('in $n days', 'en $n días'));
                }(), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: x.exam && calDays(today, x.date) <= 7 ? C.amber : C.faint)),
              ]),
          ]),
        ],
      ]),
    );
  }
}

class _DayDots extends StatelessWidget {
  const _DayDots({required this.day, required this.today, required this.tasks, required this.events, required this.marks});
  final DateTime day, today;
  final List<Task> tasks;
  final List<CalEvent> events;
  final List<Color> marks;

  static const _max = 8;

  @override
  Widget build(BuildContext context) {
    final isToday = day == today;
    final weekend = day.weekday >= 6;
    final dots = <Widget>[
      for (final c in marks) _dot(ring: c),
      for (final e in events) _dot(fill: Color(e.color)),
      for (final t in tasks) t.isDone ? _dot(fill: C.dim) : _dot(ring: C.muted, thin: true),
    ];
    final more = dots.length - _max;
    return Hover(
      onTap: () => showDayCard(context, day: day, from: Offset.zero, tasks: () => _dueOn(AppState.instance, day), onOpenDay: () => Nav.instance.go(Dest.calendar)),
      r: R.md,
      padding: const EdgeInsets.symmetric(vertical: Sp.sm),
      builder: (h) => Column(children: [
        Text(DateFormat('EEEEE', Lang.code).format(day).toUpperCase(), style: TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w700, color: weekend ? C.dim : C.faint)),
        const SizedBox(height: 6),
        Container(
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: isToday ? C.text : (h ? C.s5 : null), shape: BoxShape.circle),
          child: Text('${day.day}', style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: isToday ? C.bg : (weekend ? C.muted : C.text2), fontFeatures: const [ui.FontFeature.tabularFigures()])),
        ),
        const SizedBox(height: Sp.sm),
        SizedBox(
          // Dos filas de puntos como mucho; el resto se cuenta con «+N».
          height: 8 * 2 + 4,
          child: Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, children: [
            ...dots.take(more > 0 ? _max - 1 : _max),
            if (more > 0) Text('+${more + 1}', style: const TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w700, color: C.faint, height: 1)),
          ]),
        ),
      ]),
    );
  }

  Widget _dot({Color? fill, Color? ring, bool thin = false}) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle, border: ring == null ? null : Border.all(color: ring, width: thin ? 1.2 : 2)),
      );
}
