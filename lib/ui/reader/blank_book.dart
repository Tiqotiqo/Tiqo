import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/book_stats.dart';
import '../common.dart' show haptic;
import '../kit.dart';
import '../library/book_art.dart';
import '../library/book_editor.dart';
import '../library/book_intake.dart';
import 'book_files.dart';
import 'book_open.dart' show readBook;
import 'reader_kit.dart';
import 'reader_page.dart';
import 'reader_skin.dart';

class BlankBook extends StatefulWidget {
  BlankBook({super.key, required this.book});
  final Book book;

  final reading = ValueNotifier(false);

  @override
  State<BlankBook> createState() => _BlankBookState();
}

class _BlankBookState extends State<BlankBook> {
  late final _page = TextEditingController(text: b.page > 0 ? '${b.page}' : '');
  final _field = FocusNode();
  final _prefs = ReaderPrefs.load();
  bool _busy = false;
  String? _path;

  Book get b => widget.book;
  ReaderSkin get _skin => _prefs.skin;
  TextStyle get _face => _prefs.face;
  bool get _open => b.status == BookStatus.toRead || b.status == BookStatus.reading;
  bool get _ask => !b.hasFile && b.format != 'paper' && b.page == 0 && b.log.isEmpty;

  @override
  void dispose() {
    _page.dispose();
    _field.dispose();
    super.dispose();
  }

  void _turn(String path) => setState(() {
        _path = path;
        widget.reading.value = true;
      });

  Future<void> _give() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await giveFile(context, b);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) if (BookFiles.locate(b) case final p?) _turn(p);
  }

  void _read() {
    final p = BookFiles.locate(b);
    p != null ? _turn(p) : readBook(context, b);
  }

  void _onPaper() {
    haptic();
    b.format = 'paper';
    if (b.status == BookStatus.toRead) b.moveTo(BookStatus.reading);
    Vault.instance.saveBook(b);
    setState(() {});
    _toField();
  }

  void _toField() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _field.requestFocus();
      _page.selection = TextSelection(baseOffset: 0, extentOffset: _page.text.length);
    });
  }

  void _note() {
    final p = int.tryParse(_page.text.trim());
    if (p == null || p == b.page) return _toField();
    haptic();
    if (b.status == BookStatus.toRead) b.moveTo(BookStatus.reading);
    b.noteAt(p);
    if (b.pages > 0 && b.page >= b.pages) b.moveTo(BookStatus.finished);
    Vault.instance.saveBook(b);
    if (b.status == BookStatus.finished) return Navigator.pop(context);
    _page.text = '${b.page}';
    _field.unfocus();
    setState(() {});
  }

  Future<void> _edit() async {
    await editBook(context, b);
    if (!mounted) return;
    if (!Vault.instance.books.containsKey(b.id)) return Navigator.pop(context);
    setState(() => _page.text = b.page > 0 ? '${b.page}' : '');
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    return AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : Mo.panel,
      switchInCurve: Mo.enter,
      layoutBuilder: (now, old) => Stack(fit: StackFit.expand, children: [...old, ?now]),
      child: path != null ? ReaderPage(key: const ValueKey('read'), book: b, path: path) : KeyedSubtree(key: const ValueKey('blank'), child: _spread(context)),
    );
  }

  Widget _title({required bool big}) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: big ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
        Text(b.title.isEmpty ? tr('Untitled', 'Sin título') : b.title, maxLines: 4, overflow: TextOverflow.ellipsis, textAlign: big ? TextAlign.center : TextAlign.start, style: _face.copyWith(fontSize: big ? Fs.x3 : Fs.x2, height: 1.25, fontWeight: FontWeight.w700, color: _skin.title)),
        if (b.author.isNotEmpty) ...[SizedBox(height: big ? Sp.md : Sp.xs), Text(b.author, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: big ? TextAlign.center : TextAlign.start, style: _face.copyWith(fontSize: big ? Fs.lg : Fs.md, color: _skin.soft))],
      ]);

  Widget _spread(BuildContext context) {
    final skin = _skin, size = MediaQuery.sizeOf(context), safe = MediaQuery.paddingOf(context);
    final two = _prefs.opensInTwo(size), phone = size.width < 700;
    final body = AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : Mo.panel,
      switchInCurve: Mo.enter,
      switchOutCurve: Mo.exit,
      layoutBuilder: (now, old) => Stack(children: [...old, ?now]),
      child: _ask ? _asking() : _telling(),
    );
    final page = Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(phone ? Sp.xl : Sp.x3, safe.top + 64, phone ? Sp.xl : Sp.x3, safe.bottom + MediaQuery.viewInsetsOf(context).bottom + Sp.x3),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!two) ...[
              Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 168), child: BookPlate(b, wide: 2.3))),
              const SizedBox(height: Sp.lg),
              _title(big: false),
              const SizedBox(height: Sp.xl),
            ],
            body,
          ]),
        ),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (skin.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context)},
        child: Focus(
          autofocus: true,
          child: Material(
            color: skin.page,
            child: Stack(fit: StackFit.expand, children: [
              if (two)
                Row(children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(Sp.x3),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            ConstrainedBox(constraints: BoxConstraints(maxHeight: size.height * .44), child: BookPlate(b)),
                            const SizedBox(height: Sp.x2),
                            _title(big: true),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: page),
                ])
              else
                page,
              if (two) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Fold(skin.dark)))),
              Positioned(left: 0, right: 0, top: 0, height: safe.top + 56, child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [.6, 1], colors: [skin.page.withValues(alpha: two ? 0 : 1), skin.page.withValues(alpha: 0)]))))),
              Positioned(left: Sp.md, top: safe.top + Sp.sm, child: InkIcon(Ic.chevronLeft, skin: skin, tip: tr('Close the book', 'Cerrar el libro'), size: 44, onTap: () => Navigator.pop(context))),
              Positioned(right: Sp.md, top: safe.top + Sp.sm, child: InkIcon(Ic.pencil, skin: skin, tip: tr('Its details', 'Su ficha'), size: 44, onTap: _edit)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _line(String t) => Text(t, style: _face.copyWith(fontSize: Fs.x2, height: 1.35, fontWeight: FontWeight.w500, color: _skin.title));
  Widget _sub(String t) => Text(t, style: _face.copyWith(fontSize: Fs.md, height: 1.6, color: _skin.soft));
  Widget _fileBtn(String label, {bool strong = false}) => InkBtn(_busy ? tr('Opening…', 'Abriendo…') : label, icon: _busy ? null : Ic.upload, skin: _skin, strong: strong, onTap: _give);

  Widget _asking() => Column(key: const ValueKey('ask'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        _line(tr('This book has no pages here yet', 'Este libro aún no tiene páginas aquí')),
        const SizedBox(height: Sp.sm),
        _sub(BookFiles.ready
            ? tr('If you have the EPUB or PDF, add it and start reading. If yours is on paper, tell me the page you\'re on and I\'ll keep count.', 'Si tienes el EPUB o el PDF, añádelo y empieza a leer. Si el tuyo es de papel, dime por qué página vas y llevo la cuenta.')
            : tr('If yours is on paper, tell me the page you\'re on and I\'ll keep count.', 'Si el tuyo es de papel, dime por qué página vas y llevo la cuenta.')),
        const SizedBox(height: Sp.xl),
        Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
          if (BookFiles.ready) _fileBtn(tr('Add the file to read it here', 'Añadir el archivo para leerlo aquí'), strong: true),
          InkBtn(tr('I read it on paper', 'Lo leo en papel'), icon: Ic.bookmark, skin: _skin, strong: !BookFiles.ready, onTap: _onPaper),
        ]),
      ]);

  String _pages(int n) => n == 1 ? tr('1 page', '1 página') : tr('$n pages', '$n páginas');
  String _day(DateTime d) => DateFormat(tr('MMM d', 'd MMM'), Lang.code).format(d);
  String _far(DateTime d) => DateFormat(d.year == DateTime.now().year ? tr('MMMM d', "d 'de' MMMM") : tr('MMMM d, y', "d 'de' MMMM 'de' y"), Lang.code).format(d);

  Widget _telling() {
    final s = BookStats.of(b), tone = bookPigment(b, dark: _skin.dark), many = s.days.length >= 2;
    final reads = b.hasFile && BookFiles.ready, notes = !b.hasFile && _open;
    return Column(key: const ValueKey('tell'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _where(notes),
      if (b.pages > 0 && b.page > 0) ...[
        const SizedBox(height: Sp.md),
        _Stroke(b.progress, tone: tone, line: _skin.line),
        if (b.status == BookStatus.reading && b.left > 0) ...[const SizedBox(height: Sp.sm), _sub(b.left == 1 ? tr('1 page to go', 'Te queda 1 página') : tr('${b.left} pages to go', 'Te quedan ${b.left} páginas'))],
      ],
      if (many) ...[
        const SizedBox(height: Sp.x2),
        _DayStrokes(s.strokes(), tone: tone, skin: _skin, face: _face, day: _day),
        const SizedBox(height: Sp.lg),
        for (final (l, v) in _facts(s)) _Entry(l, v, skin: _skin, face: _face),
      ] else ...[
        const SizedBox(height: Sp.lg),
        _sub(_early(s)),
      ],
      const SizedBox(height: Sp.xl),
      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
        if (reads) InkBtn(b.page > 0 || b.place.isNotEmpty ? tr('Keep reading', 'Seguir leyendo') : tr('Read', 'Leer'), icon: Ic.book, skin: _skin, strong: true, onTap: _read),
        if (notes) InkBtn(tr('Note my page', 'Apuntar página'), icon: Ic.bookmark, skin: _skin, strong: true, onTap: _note),
        if (!b.hasFile && BookFiles.ready) _fileBtn(tr('Add the file to read it here', 'Añadir el archivo para leerlo aquí')),
      ]),
    ]);
  }

  String _early(BookStats s) {
    if (s.days case [final d]) return tr('First day noted: ${_pages(d.pages)}. With one more day you\'ll start to see your pace.', 'Primer día apuntado: ${_pages(d.pages)}. Con otro día más empezarás a ver tu ritmo.');
    if (s.readDays > 0) return s.readDays == 1 ? tr('You\'ve read on 1 day. When your page moves, your pace shows up here.', 'Has leído 1 día. Cuando avances de página, aquí verás tu ritmo.') : tr('You\'ve read on ${s.readDays} days. When your page moves, your pace shows up here.', 'Has leído ${s.readDays} días. Cuando avances de página, aquí verás tu ritmo.');
    if (b.hasFile) return tr('Read a little and your pace shows up here.', 'Lee un poco y aquí verás tu ritmo.');
    if (b.page > 0) return tr('I count from page ${b.page}. Next time you note your page you\'ll see how much you\'ve read.', 'Cuento desde la página ${b.page}. La próxima vez que apuntes verás cuánto has leído.');
    return tr('Any page will do: I start counting from there.', 'Vale cualquiera: desde ahí empiezo a contar.');
  }

  List<(String, String)> _facts(BookStats s) {
    final gap = (s.thisWeek - s.weekBefore).abs();
    return [
      if (s.perDay case final n?) (tr('Each day you read', 'Cada día que lees'), _pages(n)),
      if (s.trend case final t?)
        (
          tr('Last 7 days', 'Últimos 7 días'),
          switch (t) {
            ReadTrend.up => tr('${_pages(s.thisWeek)}, $gap more than before', '${_pages(s.thisWeek)}, $gap más que antes'),
            ReadTrend.same => tr('${_pages(s.thisWeek)}, same as before', '${_pages(s.thisWeek)}, como antes'),
            ReadTrend.down => tr('${_pages(s.thisWeek)}, $gap fewer than before', '${_pages(s.thisWeek)}, $gap menos que antes'),
          }
        ),
      (tr('Best day', 'Tu mejor día'), _pages(s.best)),
      (tr('Days read', 'Días leídos'), tr('${s.readDays} since ${_day(s.since!)}', '${s.readDays} desde el ${_day(s.since!)}')),
      if (s.finish case final d?) (tr('At this pace, done by', 'A este ritmo, lo acabas'), tr(_far(d), 'el ${_far(d)}')),
    ];
  }

  Widget _where(bool notes) {
    final big = _face.copyWith(fontSize: Fs.x3, height: 1.2, fontWeight: FontWeight.w700, color: _skin.title), soft = _face.copyWith(fontSize: Fs.lg, fontWeight: FontWeight.w500, color: _skin.soft);
    final of = b.pages > 0 ? tr('of ${b.pages}', 'de ${b.pages}') : '';
    if (!notes) return Text.rich(TextSpan(text: b.page > 0 ? tr('Page ${b.page} ', 'Página ${b.page} ') : _pages(b.pages), style: big, children: [if (b.page > 0) TextSpan(text: of, style: soft)]));
    final line = UnderlineInputBorder(borderSide: BorderSide(color: _skin.faint));
    return Wrap(spacing: Sp.sm, runSpacing: Sp.xs, crossAxisAlignment: WrapCrossAlignment.end, children: [
      Padding(padding: const EdgeInsets.only(bottom: Sp.sm), child: Text(b.page > 0 ? tr('On page', 'Voy por la') : tr('What page are you on?', '¿Por qué página vas?'), style: b.page > 0 ? soft : _face.copyWith(fontSize: Fs.x2, height: 1.35, fontWeight: FontWeight.w500, color: _skin.title))),
      Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      SizedBox(
        width: MediaQuery.textScalerOf(context).scale(92),
        child: TextField(
          controller: _page,
          focusNode: _field,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
          cursorColor: _skin.title,
          onSubmitted: (_) => _note(),
          style: big,
          decoration: InputDecoration(isDense: true, filled: false, contentPadding: const EdgeInsets.only(bottom: Sp.xs), border: line, enabledBorder: line, focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: _skin.title, width: 1.5))),
        ),
      ),
      if (of.isNotEmpty) Flexible(child: Padding(padding: const EdgeInsets.only(left: Sp.sm, bottom: Sp.sm), child: Text(of, style: soft))),
      ]),
    ]);
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.label, this.value, {required this.skin, required this.face});
  final String label, value;
  final ReaderSkin skin;
  final TextStyle face;

  @override
  Widget build(BuildContext context) {
    final a = Text(label, style: face.copyWith(fontSize: Fs.md, height: 1.45, color: skin.soft));
    final z = Text(value, textAlign: TextAlign.end, style: face.copyWith(fontSize: Fs.md, height: 1.45, fontWeight: FontWeight.w600, color: skin.title));
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: LayoutBuilder(builder: (context, c) {
          double wide(Text t) => (TextPainter(text: TextSpan(text: t.data, style: t.style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout()).width;
          if (wide(a) + wide(z) + 28 > c.maxWidth) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [a, Text(value, style: z.style)]);
          return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            a,
            Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(Sp.sm, 0, Sp.sm, 6), child: CustomPaint(size: const Size(double.infinity, 2), painter: _Leader(skin.faint)))),
            z,
          ]);
        }),
      ),
    );
  }
}

class _Leader extends CustomPainter {
  const _Leader(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color.withValues(alpha: .55);
    for (var x = size.width - 1; x > 0; x -= 6) {
      canvas.drawCircle(Offset(x, 1), .9, p);
    }
  }

  @override
  bool shouldRepaint(_Leader old) => old.color != color;
}

void _brush(Canvas canvas, Rect r, Color tone, int seed, {bool across = false}) {
  final rnd = Random(seed), wide = across ? r.height : r.width, long = across ? r.width : r.height;
  final n = (wide / 2.6).round().clamp(3, 9), hair = wide / n, tip = rnd.nextInt(n), h = HSLColor.fromColor(tone);
  for (var i = 0; i < n; i++) {
    final w = hair * (1.25 + rnd.nextDouble() * .5), short = i == tip ? 0.0 : rnd.nextDouble() * min(long * .3, wide * .7), foot = rnd.nextDouble() * min(long * .1, 2.5);
    final at = (i + .5) * hair, a = foot + w / 2, z = max(a, long - short - w / 2);
    final p = Paint()
      ..color = h.withHue((h.hue + (rnd.nextDouble() - .5) * 26 + 360) % 360).withLightness((h.lightness + (rnd.nextDouble() - .5) * .16).clamp(0, 1)).toColor().withValues(alpha: .9)
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    across ? canvas.drawLine(Offset(r.left + a, r.top + at), Offset(r.left + z, r.top + at), p) : canvas.drawLine(Offset(r.left + at, r.bottom - a), Offset(r.left + at + (rnd.nextDouble() - .5) * 1.4, r.bottom - z), p);
  }
}

class _Stroke extends StatelessWidget {
  const _Stroke(this.value, {required this.tone, required this.line});
  final double value;
  final Color tone, line;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: reduceMotion ? Duration.zero : Mo.panel,
        curve: Mo.settle,
        builder: (_, t, _) => CustomPaint(size: const Size(double.infinity, 10), painter: _StrokePainter(t, tone, line)),
      );
}

class _StrokePainter extends CustomPainter {
  const _StrokePainter(this.t, this.tone, this.line);
  final double t;
  final Color tone, line;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2, w = size.width * t;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()
      ..color = line
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round);
    if (w <= 0) return;
    _brush(canvas, Rect.fromLTWH(0, 0, max(w, 6), size.height), tone, 31, across: true);
  }

  @override
  bool shouldRepaint(_StrokePainter old) => old.t != t || old.tone != tone || old.line != line;
}

class _DayStrokes extends StatelessWidget {
  const _DayStrokes(this.days, {required this.tone, required this.skin, required this.face, required this.day});
  final List<({DateTime day, int pages})> days;
  final Color tone;
  final ReaderSkin skin;
  final TextStyle face;
  final String Function(DateTime) day;

  @override
  Widget build(BuildContext context) {
    final small = face.copyWith(fontSize: Fs.xs, color: skin.faint), last = days.last.day;
    final read = days.where((d) => d.pages > 0).length;
    return Semantics(
      label: tr('Pages per day: read on $read of ${days.length} days', 'Páginas por día: leíste $read de ${days.length} días'),
      child: ExcludeSemantics(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: 96, child: CustomPaint(painter: _DayPainter(days, tone, skin.faint))),
          const SizedBox(height: Sp.sm),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(day(days.first.day), style: small), Text(calDays(last, DateTime.now()) == 0 ? tr('today', 'hoy') : day(last), style: small)]),
        ]),
      ),
    );
  }
}

class _DayPainter extends CustomPainter {
  const _DayPainter(this.days, this.tone, this.dot);
  final List<({DateTime day, int pages})> days;
  final Color tone, dot;

  @override
  void paint(Canvas canvas, Size size) {
    final top = days.fold(1, (a, d) => max(a, d.pages)), slot = size.width / days.length, w = min(slot * .66, 22.0);
    final step = days.length < 2 ? 0.0 : (size.width - w) / (days.length - 1);
    for (final (i, d) in days.indexed) {
      final x = i * step;
      if (d.pages == 0) {
        canvas.drawCircle(Offset(x + w / 2, size.height - 2), 1.6, Paint()..color = dot.withValues(alpha: .6));
      } else {
        final h = max(8.0, size.height * d.pages / top);
        _brush(canvas, Rect.fromLTWH(x, size.height - h, w, h), tone, d.day.day * 31 + d.day.month);
      }
    }
  }

  @override
  bool shouldRepaint(_DayPainter old) => old.days != days || old.tone != tone || old.dot != dot;
}

class _Fold extends CustomPainter {
  const _Fold(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromCenter(center: size.center(Offset.zero), width: 72, height: size.height), ink = Colors.black.withValues(alpha: dark ? .3 : .06);
    canvas.drawRect(r, Paint()..shader = LinearGradient(colors: [ink.withValues(alpha: 0), ink, ink.withValues(alpha: 0)]).createShader(r));
  }

  @override
  bool shouldRepaint(_Fold old) => old.dark != dark;
}
