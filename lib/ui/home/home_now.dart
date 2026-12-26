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

String _short(DateTime d) => DateFormat(Lang.es ? 'd MMM' : 'MMM d', Lang.code).format(d).replaceAll('.', '');

/// Lo que viene con fecha: exámenes de las asignaturas y cuentas atrás.
List<({String title, DateTime date, Color color, bool exam, String subject})> _comingDates(AppState s, DateTime today, {int days = 60}) {
  final out = <({String title, DateTime date, Color color, bool exam, String subject})>[];
  for (final sub in Vault.instance.subjects.values) {
    for (final e in sub.exams) {
      final d = dateOnly(e.date);
      if (d.isBefore(today) || calDays(today, d) > days || e.grade != null) continue;
      out.add((title: tr('${sub.name} ${Exam.label(e.kind).toLowerCase()}', '${Exam.label(e.kind)} de ${sub.name}'), date: d, color: Color(sub.color), exam: true, subject: sub.id));
    }
  }
  for (final c in s.countdowns.values) {
    final d = c.nextDate(today);
    if (d.isBefore(today) || calDays(today, d) > days) continue;
    out.add((title: c.title, date: d, color: Color(c.color), exam: false, subject: ''));
  }
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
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
    final late = [
      for (final t in s.tasks.values)
        if (t.shownOpen && !t.isNote && !t.template && t.due != null && dateOnly(t.due!).isBefore(today)) t,
    ];
    final next = [...late, ...todays.where((t) => t.shownOpen)];
    final overdue = late.where((t) => t.isOpen).toList();
    final open = todays.where((t) => t.isOpen).toList();
    final dates = _comingDates(s, today);
    final exam = dates.where((d) => d.exam).firstOrNull;
    final examIn = exam == null ? null : calDays(today, exam.date);
    final reading = destOn(Dest.library) ? readingNow() : const <Book>[];

    final line = <List<(String, bool)>>[
      if (open.isNotEmpty) [('${open.length}', true), (tr(' for today', ' para hoy'), false)],
      if (open.isEmpty && todays.isNotEmpty) [(tr('today is done', 'hoy está hecho'), true)],
      if (overdue.isNotEmpty) [(overdue.length == 1 ? tr('1 overdue', '1 vencida') : tr('${overdue.length} overdue', '${overdue.length} vencidas'), true)],
      if (exam != null)
        [
          (exam.title, true),
          (examIn! < 2 ? ' ' : tr(' in ', ' en '), false),
          (examIn == 0 ? tr('today', 'hoy') : (examIn == 1 ? tr('tomorrow', 'mañana') : tr('$examIn\u00A0days', '$examIn\u00A0días')), true),
        ],
    ];

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 760;
      final k = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
      final roomy = c.maxWidth > 980 * k;
      final beside = roomy && dates.isNotEmpty && s.setting('homeNow', true) && s.setting('homeComing', true);
      final jot = QuickAdd(sel: const Sel.smart(SmartList.inbox), hint: tr('Jot something down: "Call Ana tomorrow 5pm #work"', 'Apunta algo: «Llamar a Ana mañana 17:00 #trabajo»'));
      final side = c.maxWidth > 1000 ? 40.0 : (c.maxWidth > 560 ? Sp.x2 - 2 : Sp.lg);
      return SingleChildScrollView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(side, Sp.lg, side, Sp.x3 + Sp.lg),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (onMenu != null) ...[_NowBar(onMenu: onMenu), const SizedBox(height: Sp.md)],
              Entrance(
                offset: 14,
                child: _Moment(
                  name: momentName(now, open: open.length + overdue.length, examIn: examIn),
                  date: toBeginningOfSentenceCase(DateFormat(Lang.es ? "EEEE d 'de' MMMM" : 'EEEE, MMMM d', Lang.code).format(now)),
                  line: line.isEmpty
                      ? [(tr('Nothing pending. A good moment to get ahead.', 'Nada pendiente. Buen momento para adelantar.'), false)]
                      : [for (final (i, bits) in line.indexed) ...[if (i > 0) (', ', false), ...bits], ('.', false)],
                  wide: wide,
                  options: onMenu == null,
                ),
              ),
              const SizedBox(height: Sp.lg),
              if (s.setting('homeQuickAdd', true))
                Entrance(
                  delay: const Duration(milliseconds: 60),
                  offset: 14,
                  child: roomy
                      ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: jot),
                          const SizedBox(width: Sp.md),
                          _Shortcuts(height: k == 1 ? 47 : null),
                        ])
                      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [jot, const SizedBox(height: Sp.md), const _Shortcuts()]),
                )
              else
                const _Shortcuts(),
              SizedBox(height: roomy ? Sp.xl + 4 : Sp.x3),
              if (beside)
                Entrance(
                  delay: const Duration(milliseconds: 120),
                  offset: 16,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 5,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _Section(title: tr('Now', 'Ahora'), meta: todays.isEmpty ? null : tr('${todays.length - open.length} of ${todays.length} done today', '${todays.length - open.length} de ${todays.length} hechas hoy'), action: (tr('Today', 'Hoy'), () => Nav.instance.go(Dest.today))),
                        _Next(tasks: next, rested: todays.isNotEmpty),
                      ]),
                    ),
                    const SizedBox(width: Sp.xl),
                    Expanded(
                      flex: 3,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _Section(title: tr('Days to go', 'Días que faltan')),
                        _DaysToGo(today: today, dates: dates),
                      ]),
                    ),
                  ]),
                )
              else if (s.setting('homeNow', true)) ...[_Section(title: tr('Now', 'Ahora'), meta: todays.isEmpty ? null : tr('${todays.length - open.length} of ${todays.length} done today', '${todays.length - open.length} de ${todays.length} hechas hoy'), action: (tr('Today', 'Hoy'), () => Nav.instance.go(Dest.today))),
              Entrance(delay: const Duration(milliseconds: 120), offset: 16, child: _Next(tasks: next, rested: todays.isNotEmpty))],
              if (s.setting('homeReading', true) && reading.isNotEmpty) ...[
                const SizedBox(height: Sp.x3),
                _Section(title: tr('Reading', 'Leyendo'), meta: reading.length == 1 ? null : tr('${reading.length} books on the go', '${reading.length} libros a medias'), action: (tr('Library', 'Biblioteca'), () => Nav.instance.go(Dest.library))),
                Entrance(
                  delay: const Duration(milliseconds: 160),
                  offset: 16,
                  child: LayoutBuilder(builder: (_, c) {
                    final two = c.maxWidth > 760 && reading.length > 1;
                    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: ReadingCard(book: reading.first)),
                      if (two) ...[const SizedBox(width: Sp.md), Expanded(child: ReadingCard(book: reading[1]))],
                    ]);
                  }),
                ),
              ],
              if (s.setting('homeRecent', true)) const _Recent(),
              if (s.setting('homeComing', true)) ...[const SizedBox(height: Sp.x3),
              _Section(title: tr('Coming up', 'Lo que viene'), meta: tr('next two weeks', 'próximas dos semanas'), action: (tr('Calendar', 'Calendario'), () => Nav.instance.go(Dest.calendar))),
              Entrance(delay: const Duration(milliseconds: 220), offset: 16, child: _Fortnight(today: today, dates: dates, list: !beside))],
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
  const _Moment({required this.name, required this.date, required this.line, required this.wide, this.options = false});
  final String name, date;

  final List<(String, bool)> line;
  final bool wide;
  final bool options;

  @override
  Widget build(BuildContext context) {
    final h = wide ? 240.0 : 208.0;
    final photo = _photo();
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.xl),
      child: SizedBox(
        height: h,
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(color: C.s1),
          if (photo == null) const _Sky(),
          Positioned.fill(child: GestureDetector(behavior: HitTestBehavior.translucent, onSecondaryTapUp: (d) => _photoMenu(context, d.globalPosition))),
          if (photo == null)
            _words(context, C.faint, C.text, C.faint)
          else
            VeiledPhoto(
              id: momentPhotoKey,
              image: MemoryImage(photo),
              text: (box) => _wordsAt(context, box),
              child: (darkInk) => darkInk ? _words(context, Lt.text2, Lt.text, Lt.text2) : _words(context, Dk.text2, Dk.text, Dk.text2),
            ),
          if (wide && photo == null) const Positioned.fill(child: _Horizon()),
          if (options) const Positioned(top: Sp.md, right: Sp.md, child: _Options()),
        ]),
      ),
    );
  }

  EdgeInsets get _pad => EdgeInsets.fromLTRB(wide ? 32 : Sp.xl, Sp.xl, Sp.xl, wide ? 28 : Sp.xl);
  TextStyle get _dateStyle => TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500);
  TextStyle get _nameStyle => TextStyle(fontSize: wide ? 48 : Fs.x3 + 4, fontWeight: FontWeight.w700, letterSpacing: wide ? -1.8 : -1.2, height: 1.05);
  TextStyle get _lineStyle => TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, letterSpacing: -.4, height: 1.3);
  TextSpan _lineSpan(TextStyle style, Color? firm) => TextSpan(style: style, children: [for (final (t, on) in line) TextSpan(text: t, style: on ? TextStyle(color: firm, fontWeight: FontWeight.w700) : null)]);

  Rect _wordsAt(BuildContext context, Size box) {
    final room = max(1.0, box.width - _pad.horizontal), base = DefaultTextStyle.of(context).style;
    var w = 0.0, h = Sp.xs + Sp.sm;
    for (final (span, lines, most) in [
      (TextSpan(text: date, style: base.merge(_dateStyle)), 1, room),
      (TextSpan(text: name, style: base.merge(_nameStyle)), 1, room),
      (_lineSpan(base.merge(_lineStyle), null), 2, min(room, 520.0)),
    ]) {
      final tp = TextPainter(text: span, textDirection: ui.TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: lines)..layout(maxWidth: most);
      w = max(w, tp.width);
      h += tp.height;
      tp.dispose();
    }
    final low = box.height - _pad.bottom;
    return Rect.fromLTRB(_pad.left, max(0, low - h), _pad.left + w, low);
  }

  Widget _words(BuildContext context, Color soft, Color firm, Color plain) => IgnorePointer(
        child: Padding(
          padding: _pad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
            Text(date, style: _dateStyle.copyWith(color: soft)),
            const SizedBox(height: Sp.xs),
            FitText(name, minScale: .6, style: _nameStyle.copyWith(color: firm)),
            const SizedBox(height: Sp.sm),
            FractionallySizedBox(
              widthFactor: wide && _photo() == null ? .43 : 1,
              alignment: Alignment.centerLeft,
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Text.rich(_lineSpan(_lineStyle.copyWith(color: plain), firm), maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ]),
        ),
      );
}

Future<void> _photoMenu(BuildContext context, Offset at) async {
  final has = Vault.instance.blob(momentPhotoKey) != null;
  final r = await menuAt<String>(context, at, [
    MenuOpt('photo', has ? tr('Change header photo…', 'Cambiar foto de la cabecera…') : tr('Header photo…', 'Foto en la cabecera…'), icon: Ic.imagePlus),
    if (has) MenuOpt('place', tr('Reposition photo', 'Recolocar foto'), icon: Ic.gallery),
    if (has) MenuOpt('photoOff', tr('Back to the dot sky', 'Volver al cielo de puntos'), icon: Ic.x),
  ]);
  if (r != null && context.mounted) runMomentPhoto(context, r);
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
    final k = day ? ((hour - 6.5) / 14).clamp(0.0, 1.0) : (((hour + 24 - 20.5) % 24) / 10).clamp(0.0, 1.0);
    final sun = Offset(size.width * skyX(hour), size.height * ((day ? .74 : .5) - (day ? .5 : .2) * sin(k * pi)));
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
  bool shouldRepaint(_SkyPainter old) => old.now.minute != now.minute || old.now.hour != now.hour;
}

double skyX(double hour) => .46 + .5 * ((hour - 6) / 18).clamp(0.0, 1.0);

class _Horizon extends StatelessWidget {
  const _Horizon();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final marks = <({DateTime at, String title, Color color, bool done, bool event, VoidCallback open})>[
      for (final t in _dueOn(s, today))
        if (t.hasTime) (at: t.due!, title: t.title, color: s.colorOf(t), done: !t.isOpen, event: false, open: () => openTask(context, t)),
      for (final e in s.eventsOn(today))
        if (!e.allDay && dateOnly(e.start) == today) (at: e.start, title: e.title, color: Color(e.color), done: e.end.isBefore(now), event: true, open: () => showEvent(context, e)),
    ];
    double hour(DateTime d) => d.hour + d.minute / 60;
    return LayoutBuilder(builder: (context, c) {
      final y = c.maxHeight - 46;
      return Stack(children: [
        Positioned(
          left: c.maxWidth * skyX(6),
          width: c.maxWidth * (skyX(24) - skyX(6)),
          top: y,
          height: 1,
          child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.transparent, C.lineStrong, C.lineStrong, Colors.transparent], stops: [0, .12, .88, 1]))),
        ),
        for (final h in const [9, 12, 15, 18, 21])
          Positioned(
            left: c.maxWidth * skyX(h.toDouble()) - 20,
            width: 40,
            top: y + 14,
            child: Text(fmtHour(h), textAlign: TextAlign.center, maxLines: 1, style: TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: C.dim, fontFeatures: [ui.FontFeature.tabularFigures()])),
          ),
        Positioned(
          left: c.maxWidth * skyX(hour(now)) - 1,
          top: y - 9,
          child: Container(width: 2, height: 18, decoration: BoxDecoration(color: nowColor, borderRadius: BorderRadius.circular(R.pill))),
        ),
        for (final m in marks)
          Positioned(
            left: c.maxWidth * skyX(hour(m.at)) - 14,
            top: y - 14,
            child: Tooltip(
              message: '${fmtTime(m.at)}  ${m.title}',
              preferBelow: false,
              child: Hover(
                onTap: m.open,
                r: R.pill,
                scale: .9,
                color: Colors.transparent,
                hoverColor: Colors.transparent,
                builder: (h) => SizedBox(
                  width: 28,
                  height: 28,
                  child: Center(
                    child: AnimatedContainer(
                      duration: Mo.fast,
                      curve: Mo.pop,
                      width: h ? 7 : 5,
                      height: h ? 22 : 16,
                      decoration: BoxDecoration(color: m.done ? C.ghost : pigment(m.color), borderRadius: BorderRadius.circular(R.pill)),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

/// Tres o cuatro atajos en fichas, debajo de la caja de apuntar (1.35).
class _Shortcuts extends StatelessWidget {
  const _Shortcuts({this.height});

  final double? height;

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, VoidCallback)>[
      (Ic.timer, tr('Focus', 'Concentrarme'), () => Nav.instance.go(Dest.focus)),
      (Ic.fileText, tr('New note', 'Nueva nota'), () {
        Nav.instance.go(Dest.notes);
        NoteNav.instance.openNote(Vault.instance.newNote().id);
      }),
      (Ic.chatAi, tr('Ask Tiqo', 'Pídeselo a Tiqo'), () => askTiqo(context)),
      if (Vault.instance.subjects.isNotEmpty) (Ic.student, tr('Study', 'Estudiar'), () => Nav.instance.go(Dest.study)),
    ];
    return Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
      for (final (icon, label, onTap) in items) SizedBox(height: height, child: height == null ? Btn(label, icon: icon, ghost: true, onTap: onTap) : Center(widthFactor: 1, child: Btn(label, icon: icon, ghost: true, onTap: onTap))),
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
              Flexible(flex: 3, child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, letterSpacing: -.4, color: C.text))),
              if (meta != null) ...[
                const SizedBox(width: Sp.md),
                Flexible(flex: 2, child: Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(meta!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)))),
              ],
            ]),
          ),
          if (action != null) Transform.translate(offset: const Offset(Sp.md, 0), child: Btn(action!.$1, dense: true, ghost: true, onTap: action!.$2)),
        ]),
      );
}

class _Next extends StatefulWidget {
  const _Next({required this.tasks, required this.rested});
  final List<Task> tasks;

  final bool rested;

  @override
  State<_Next> createState() => _NextState();
}

class _NextState extends State<_Next> {
  String? _key, _last;

  final _fromCard = <String>{};
  bool _born = false;

  @override
  Widget build(BuildContext context) {
    final rested = widget.rested;
    final list = [...widget.tasks]..sort((a, b) {
        final at = a.due!, bt = b.due!;
        final d = dateOnly(at).compareTo(dateOnly(bt));
        if (d != 0) return d;
        if (a.hasTime != b.hasTime) return a.hasTime ? -1 : 1;
        final c = at.compareTo(bt);
        return c != 0 ? c : b.priority.index.compareTo(a.priority.index);
      });
    if (list.isEmpty && (rested || startPicksNow().isEmpty)) {
      return Panel(
        r: R.xl,
        color: C.s2,
        padding: const EdgeInsets.all(Sp.xl),
        child: Row(children: [
          if (mascotOn) ...[Mascot(mood: TiqoMood.happy, size: 64), const SizedBox(width: Sp.lg)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Nothing left for today', 'No queda nada para hoy'), style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w700, color: C.text)),
              const SizedBox(height: 2),
              Text(rested ? tr('Close it and go live a little. Tomorrow is another day.', 'Ciérralo y vive un poco. Mañana será otro día.') : tr('Write above whatever is on your mind and I\'ll tell you where to start.', 'Apunta arriba lo que te ronde y te digo por dónde empezar.'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted)),
            ]),
          ),
        ]),
      );
    }
    final today = dateOnly(DateTime.now());
    final picks = startPicksNow();
    final first = (picks.where((p) => p.key == _key).firstOrNull ?? picks.firstOrNull)?.task;
    if (_last != null && AppState.instance.tasks[_last]?.isOpen == false) _fromCard.add(_last!);
    _last = first?.id;
    _fromCard.removeWhere((id) => AppState.instance.tasks[id]?.isOpen ?? true);
    list.removeWhere((t) => _fromCard.contains(t.id));
    final others = list.where((t) => t.id != first?.id).toList(), shown = {for (final t in others.take(5)) t.id, ?first?.id};
    final born = _born;
    _born = true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      StartCard(onPick: (k) => setState(() => _key = k)),
      if (others.isNotEmpty) ...[
        const SizedBox(height: Sp.md),
        for (final n in list)
          if (shown.contains(n.id)) _Slip(key: ValueKey(n.id), open: n.id != first?.id, born: born, child: _NowRow(task: n, today: today)),
        if (others.length > 5)
          Hover(
            onTap: () => Nav.instance.go(Dest.today),
            r: R.sm,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: Sp.sm),
            builder: (_) => Text(tr('and ${others.length - 5} more in Today', 'y ${others.length - 5} más en Hoy'), style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint)),
          ),
      ],
    ]);
  }
}

class _Slip extends StatelessWidget {
  const _Slip({super.key, required this.open, required this.born, required this.child});
  final bool open, born;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: open && !born ? 1 : 0, end: open ? 1 : 0),
        duration: reduceMotion ? Duration.zero : Mo.panel,
        curve: Mo.move,
        child: child,
        builder: (_, v, child) => v == 0 && !open
            ? const SizedBox.shrink()
            : ClipRect(clipBehavior: v == 1 ? Clip.none : Clip.hardEdge, child: Align(alignment: Alignment.topCenter, heightFactor: v, child: Opacity(opacity: v, child: child))),
      );
}

/// Una tarea de la lista de Ahora: círculo que se marca (y enseña el ✓ al pasar), título y, a la derecha, lo
/// que tiene dentro (subtareas, checklist, notas, repetición) y la hora o la fecha.
class _NowRow extends StatefulWidget {
  const _NowRow({required this.task, required this.today});
  final Task task;
  final DateTime today;

  @override
  State<_NowRow> createState() => _NowRowState();
}

class _NowRowState extends State<_NowRow> {
  bool _hc = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    return TaskLeave(task: t, child: TaskSpot(id: t.id, child: _row(t)));
  }

  Widget _row(Task t) {
    final done = !t.isOpen, on = done || _hc;
    return Hover(
      onTap: () => openTask(context, t),
      r: R.sm,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: Sp.sm),
      builder: (_) => Row(children: [
        Semantics(
          button: true,
          label: done ? tr('Reopen', 'Reabrir') : tr('Complete', 'Completar'),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hc = true),
            onExit: (_) => setState(() => _hc = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => finishTask(context, t),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: done ? 1 : 0),
                  duration: const Duration(milliseconds: 320),
                  curve: Mo.enter,
                  builder: (_, v, child) => Transform.scale(scale: done ? 1 + sin(v * pi) * .22 : 1, child: child),
                  child: AnimatedContainer(
                    duration: Mo.fast,
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: done ? C.text : (_hc ? C.s6 : null), border: Border.all(color: done ? C.text : (_hc ? C.text2 : C.muted), width: 1.5)),
                    child: on ? Icon(Ic.check, size: 11, color: done ? C.s2 : C.text) : null,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Sp.md),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: AnimatedDefaultTextStyle(
              duration: Mo.base,
              style: DefaultTextStyle.of(context).style.copyWith(fontSize: Fs.md, fontWeight: FontWeight.w600, color: done ? C.faint : C.text2),
              child: StrikeText(t.title, struck: done, maxLines: 1, color: C.faint),
            ),
          ),
        ),
        const SizedBox(width: Sp.md),
        ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 700 ? 130 : 220), child: HushedMeta(on: done, child: _TaskMeta(task: t, today: widget.today))),
      ]),
    );
  }
}

/// Lo que dice una tarea sin abrirla, siempre en el mismo orden: lista, subtareas o checklist, notas, si se
/// repite, y cuándo. Iconos en gris; el color solo en el punto de la lista y en lo vencido.
class _TaskMeta extends StatelessWidget {
  const _TaskMeta({required this.task, required this.today});
  final Task task;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    final t = task;
    final subs = s.subtasksOf(t.id).where((x) => !x.inTrash).toList();
    final checks = t.checklist;
    final total = subs.length + checks.length;
    final done = subs.where((x) => x.isDone).length + checks.where((x) => x.done).length;
    final late = t.due != null && dateOnly(t.due!).isBefore(today);
    final when = t.due == null
        ? null
        : late
            ? _short(t.due!)
            : (t.hasTime ? fmtTime(t.due!) : tr('today', 'hoy'));
    final st = TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: const [ui.FontFeature.tabularFigures()]);
    final size = 13.0;
    final bits = <Widget>[
      if (total > 0) StepDots(done, total),
      if (t.notes.trim().isNotEmpty) Tooltip(message: tr('Has notes', 'Tiene notas'), child: Icon(Ic.alignLeft, size: size, color: C.faint)),
      if (t.recurrence != null) Tooltip(message: tr('Repeats', 'Se repite'), child: Icon(Ic.repeat, size: size, color: C.faint)),
      if (when != null) Text(when, style: st.copyWith(color: late ? C.late : C.faint)),
    ];
    // En estrecho baja de línea en vez de salirse.
    return Wrap(spacing: Sp.sm + 2, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.end, children: bits);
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
              Text(board.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: kText)),
              const SizedBox(height: 4),
              Text(
                board.nodes.length == 1 ? tr('Board · 1 card', 'Tablero · 1 tarjeta') : tr('Board · ${board.nodes.length} cards', 'Tablero · ${board.nodes.length} tarjetas'),
                style: TextStyle(fontSize: Fs.xs, color: kFaint),
              ),
            ]),
          ),
        ]),
      );
}

class _DaysToGo extends StatelessWidget {
  const _DaysToGo({required this.today, required this.dates});
  final DateTime today;
  final List<({String title, DateTime date, Color color, bool exam, String subject})> dates;

  @override
  Widget build(BuildContext context) => Panel(
        r: R.xl,
        color: C.s2,
        padding: const EdgeInsets.symmetric(vertical: Sp.sm, horizontal: Sp.sm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final x in dates.take(4))
            Hover(
              onTap: () {
                if (x.exam) StudyNav.open = x.subject;
                Nav.instance.go(x.exam ? Dest.study : Dest.countdowns);
              },
              r: R.md,
              scale: .99,
              padding: const EdgeInsets.fromLTRB(Sp.sm, 9, Sp.md, 9),
              builder: (_) {
                final n = calDays(today, x.date);
                return Row(children: [
                  SizedBox(
                    width: 46,
                    child: FitText(n == 0 ? tr('Today', 'Hoy') : '$n', minScale: .6, style: TextStyle(fontSize: n == 0 ? Fs.lg : Fs.x2, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: n == 0 ? -.3 : -1, color: C.text, fontFeatures: [ui.FontFeature.tabularFigures()])),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2)),
                      const SizedBox(height: 7),
                      DotCount(max(1, n), color: x.color, rows: 1, pitch: 8),
                    ]),
                  ),
                ]);
              },
            ),
        ]),
      );
}

/// Las dos próximas semanas en puntos: cada día es una columna; cada tarea, un punto gris (hueco si sigue
/// pendiente, lleno si está hecha); cada evento, un punto de su color; un examen o una fecha marcada, un
/// aro. Debajo, las fechas que importan dichas en una línea. Tocar un día abre su carta.
class _Fortnight extends StatelessWidget {
  const _Fortnight({required this.today, required this.dates, this.list = true});
  final bool list;
  final DateTime today;
  final List<({String title, DateTime date, Color color, bool exam, String subject})> dates;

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
        if (list && dates.isNotEmpty) ...[
          const SizedBox(height: Sp.md),
          Container(height: 1, color: C.line),
          const SizedBox(height: Sp.md),
          Wrap(spacing: Sp.xl, runSpacing: Sp.sm, children: [
            for (final x in dates.take(4))
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: x.color, width: 2))),
                const SizedBox(width: Sp.sm),
                Text(x.title, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2)),
                const SizedBox(width: 6),
                Text(() {
                  final n = calDays(today, x.date);
                  return n == 0 ? tr('today', 'hoy') : (n == 1 ? tr('tomorrow', 'mañana') : tr('in $n days', 'en $n días'));
                }(), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: x.exam && calDays(today, x.date) <= 7 ? C.text : C.faint)),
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
      for (final t in tasks) t.isDone ? _dot(fill: C.dim) : _dot(ring: AppState.instance.listOf(t)?.colorValue ?? C.muted, thin: true),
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
          decoration: BoxDecoration(color: h ? C.s5 : null, borderRadius: BorderRadius.circular(R.sm)),
          child: DayNumber(day.day, today: isToday, size: Fs.lg, color: weekend ? C.muted : C.text2),
        ),
        const SizedBox(height: Sp.sm),
        SizedBox(
          // Dos filas de puntos como mucho; el resto se cuenta con «+N».
          height: 8 * 2 + 4,
          width: 52,
          child: Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 4, children: [
            ...dots.take(more > 0 ? _max - 1 : _max),
            if (more > 0) Text('+${more + 1}', style: TextStyle(fontSize: Fs.micro, fontWeight: FontWeight.w700, color: C.faint, height: 1)),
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
