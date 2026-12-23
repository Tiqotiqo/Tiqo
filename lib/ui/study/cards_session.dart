import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/flashcards.dart';
import '../../logic/tiqo_context.dart';
import '../../mobile/m_kit.dart' show M, MRound;
import '../ai/ask_tiqo.dart';
import '../common.dart';
import '../dots.dart';
import '../focus/focus_view.dart' show FocusController;
import '../kit.dart';
import '../motion/motion.dart' show NumberFlow, springTo;
import '../../logic/note_gaps.dart';
import '../notes/md_blocks.dart';
import '../notes/md_extras.dart' show noteImage;
import '../notes/notes_view.dart' show mdStyle;
import '../today/day_sentence.dart' show SentenceFact, SentenceText;
import 'paper.dart';

class CardRound {
  const CardRound(this.cards, {this.title = '', this.subjectId});
  final List<DeckCard> cards;
  final String title;
  final String? subjectId;
}

String gapText(int days) => days == 0
    ? tr('today', 'hoy')
    : days < 30
        ? '$days d'
        : days < 365
            ? tr('${(days / 30.44).round()} mo', '${(days / 30.44).round()} m')
            : tr('1 y', '1 a');

final gradeNames = [tr('Again', 'Otra vez'), tr('Hard', 'Difícil'), tr('Good', 'Bien'), tr('Easy', 'Fácil')];

class _Step {
  _Step(this.at, this.memory, this.oldId, this.requeued, this.stumbled);
  final int at;
  final String? memory;
  final String? oldId;
  final bool requeued;
  final bool stumbled;
}

class CardsSession extends StatefulWidget {
  const CardsSession({super.key, required this.round, required this.onClose, this.more});
  final CardRound round;
  final VoidCallback onClose;
  final CardRound? Function()? more;

  @override
  State<CardsSession> createState() => CardsSessionState();
}

class CardsSessionState extends State<CardsSession> with TickerProviderStateMixin {
  late List<DeckCard> _queue = [...widget.round.cards];
  late final Set<String> _all = {for (final c in _queue) c.card.id};
  final _now = <String, CardMemory?>{};
  final _stumbled = <String>{};
  final _done = <String>{};
  final _steps = <_Step>[];
  final _focus = FocusNode();
  final _spent = <String, int>{};
  int _seconds = 0;
  DateTime _since = DateTime.now();
  int _i = 0;
  bool _turned = false;
  bool _leaving = false;
  Offset _axis = const Offset(0, 1);
  Offset _drag = Offset.zero;
  Offset _out = Offset.zero;

  late final _flip = AnimationController.unbounded(vsync: this);
  late final _in = AnimationController.unbounded(vsync: this, value: 1);
  late final _go = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  late final _home = AnimationController.unbounded(vsync: this, value: 0);
  Offset _from = Offset.zero;

  bool get finished => _i >= _queue.length;
  DeckCard get _card => _queue[_i];
  CardMemory? get _memory => _now.containsKey(_card.card.id) ? _now[_card.card.id] : _card.memory;

  @override
  void initState() {
    super.initState();
    for (final c in widget.round.cards) {
      _now[c.card.id] = c.memory;
    }
    TiqoContext.show(this, _view);
    _home.addListener(() => setState(() => _drag = _from * (1 - _home.value)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    TiqoContext.hide(this);
    _logTime();
    for (final c in [_flip, _in, _go, _home]) {
      c.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  TiqoView? _view() {
    if (finished) return null;
    final c = _card;
    return TiqoView(
      kind: 'card',
      title: c.subject?.name ?? c.note.title,
      text: [
        if (c.topic != null) tr('Topic: ${c.topic!.name}', 'Tema: ${c.topic!.name}'),
        tr('Flashcard question: ${cardQuestion(c.card)}', 'Pregunta de la tarjeta: ${cardQuestion(c.card)}'),
        _turned ? tr('Answer: ${c.card.answer}', 'Respuesta: ${c.card.answer}') : tr('The answer is still hidden: don\'t give it away.', 'La respuesta sigue tapada: no la digas.'),
      ].join('\n'),
    );
  }

  Future<void> _ask() async {
    if (finished) return;
    await askTiqo(context, view: _view(), prompt: _turned ? tr('Explain this answer in simple words, with an example.', 'Explícame esta respuesta con palabras sencillas y un ejemplo.') : tr('Give me a hint without telling me the answer.', 'Dame una pista sin decirme la respuesta.'));
    if (mounted) _focus.requestFocus();
  }

  Color get _endTone => switch ({for (final c in _queue) c.subject?.color}) { final x when x.length == 1 && x.first != null => Color(x.first!), _ => C.text };

  Color get _tone => finished || _card.subject == null ? C.text2 : pigment(Color(_card.subject!.color));

  void _logTime() {
    if (FocusController.instance.running) return;
    final v = Vault.instance;
    final spent = Map.of(_spent);
    _spent.clear();
    Future.microtask(() {
      for (final e in spent.entries) {
        final s = v.subjects[e.key];
        final min = (e.value / 60).round();
        if (s == null || min == 0) continue;
        final k = dayKey(DateTime.now());
        s.log[k] = (s.log[k] ?? 0) + min;
        v.saveSubject(s);
      }
    });
  }

  void _turn([Offset? at, Size? size]) {
    if (finished || _leaving) return;
    if (!_turned) {
      if (at != null && size != null) {
        final v = Offset(at.dx / size.width * 2 - 1, (at.dy / size.height * 2 - 1) * .7);
        _axis = v.distance < .12 ? const Offset(0, 1) : Offset(v.dy, -v.dx) / v.distance;
      } else {
        _axis = const Offset(0, 1);
      }
    }
    haptic();
    setState(() => _turned = !_turned);
    springTo(_flip, _turned ? 1 : 0, Spr.present);
  }

  Future<void> _rate(Grade g) async {
    if (finished || !_turned || _leaving) return;
    final c = _card;
    final id = c.card.id;
    final now = DateTime.now();
    haptic(g == Grade.easy);
    final sec = min(60, now.difference(_since).inSeconds);
    _seconds += sec;
    if (c.subject != null) _spent[c.subject!.id] = (_spent[c.subject!.id] ?? 0) + sec;
    final again = g == Grade.again;
    _steps.add(_Step(_i, Vault.instance.memory(c.memoryId ?? id), c.memoryId, again, _stumbled.contains(id)));
    _out = _drag.dx.abs() > 40 ? Offset(_drag.dx.sign, _drag.dy / 400) : switch (g) { Grade.again => const Offset(-1, .1), Grade.hard => const Offset(-.5, 1), Grade.good => const Offset(1, .1), Grade.easy => const Offset(.4, -1) };
    setState(() => _leaving = true);
    if (!reduceMotion) await _go.forward(from: 0);
    if (!mounted) return;
    final from = _now[id];
    setState(() {
      if (again) {
        _stumbled.add(id);
        _queue.insert(min(_queue.length, _i + 1 + min(4, _queue.length - _i - 1)), c);
      } else {
        _done.add(id);
      }
      _i++;
      _reset();
    });
    _now[id] = Deck.rate(Vault.instance, c, from, g, now);
    if (finished) _logTime();
  }

  void _reset() {
    _turned = false;
    _leaving = false;
    _drag = Offset.zero;
    if (finished) return;
    _flip.value = 0;
    _go.value = 0;
    _since = DateTime.now();
    if (reduceMotion) {
      _in.value = 1;
    } else {
      _in.value = 0;
      springTo(_in, 1, Spr.present);
    }
  }

  @visibleForTesting
  void debugAnswer(Grade g) {
    _turned = true;
    _rate(g);
  }

  void undo() {
    if (_steps.isEmpty || _leaving) return;
    final x = _steps.removeLast();
    final c = _queue[x.at];
    final id = c.card.id;
    if (x.requeued) _queue.removeAt(_queue.lastIndexOf(c));
    final v = Vault.instance;
    if (x.oldId != null && x.oldId != id) v.setMemory(id, null);
    v.setMemory(x.oldId ?? id, x.memory);
    _now[id] = CardMemory.decode(x.memory);
    setState(() {
      _i = x.at;
      _done.remove(id);
      x.stumbled ? _stumbled.add(id) : _stumbled.remove(id);
      _reset();
    });
    _focus.requestFocus();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final kb = HardwareKeyboard.instance;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyZ || k == LogicalKeyboardKey.backspace) {
      undo();
      return KeyEventResult.handled;
    }
    if (kb.isControlPressed || kb.isAltPressed || kb.isMetaPressed) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.enter) {
      finished ? widget.onClose() : (_turned ? _rate(Grade.good) : _turn());
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyT) {
      _ask();
      return KeyEventResult.handled;
    }
    final n = switch (e.character) { '1' => 0, '2' => 1, '3' => 2, '4' => 3, _ => -1 };
    if (n >= 0) {
      _turned ? _rate(Grade.values[n]) : _turn();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _dragEnd(DragEndDetails d, double w) {
    final v = d.velocity.pixelsPerSecond.dx;
    if (_drag.dx.abs() > w * .28 || (v.abs() > 700 && v.sign == _drag.dx.sign)) {
      _rate(_drag.dx > 0 ? Grade.good : Grade.again);
      return;
    }
    _from = _drag;
    _home.value = 0;
    springTo(_home, 1, Spr.back);
  }

  @override
  Widget build(BuildContext context) {
    _p = Paper.watch(context);
    final phone = MediaQuery.sizeOf(context).width < 600;
    return Focus(
      focusNode: _focus,
      onKeyEvent: _key,
      child: Column(children: [
        _top(phone),
        Expanded(
          child: AnimatedSwitcher(
            duration: Mo.panel,
            switchInCurve: Mo.enter,
            switchOutCurve: Mo.exit,
            child: finished ? _end(phone) : KeyedSubtree(key: const ValueKey('round'), child: _round(phone)),
          ),
        ),
      ]),
    );
  }

  Widget _top(bool phone) {
    final left = _all.length - _done.length;
    Widget round(IconData i, String tip, VoidCallback? tap) => phone ? MRound(i, tip: tip, onTap: tap) : IconBtn(i, tip: tip, size: 40, fill: C.fill, onTap: tap);
    return Padding(
      padding: EdgeInsets.fromLTRB(phone ? M.side : Sp.xl + 2, phone ? Sp.sm : Sp.lg, phone ? M.side : Sp.xl + 2, Sp.sm),
      child: Row(children: [
        round(Ic.x, tr('Leave (Esc)', 'Salir (Esc)'), widget.onClose),
        const SizedBox(width: Sp.lg),
        Expanded(
          child: Center(
            child: finished
                ? const SizedBox.shrink()
                : _all.length > (phone ? 14 : 36)
                    ? SizedBox(width: phone ? double.infinity : 420, child: DotTrack(_done.length / _all.length, color: _tone))
                    : _dots(),
          ),
        ),
        const SizedBox(width: Sp.lg),
        if (!finished && !phone) ...[
          NumberFlow(left, prefix: tr('', 'quedan '), suffix: tr(' left', ''), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.faint)),
          const SizedBox(width: Sp.sm),
        ],
        if (!finished) ...[const PaperButton(), const SizedBox(width: Sp.sm), round(Ic.chatAi, tr('Ask Tiqo (T)', 'Pregúntale a Tiqo (T)'), _ask), const SizedBox(width: Sp.sm)],
        AnimatedOpacity(duration: Mo.fast, opacity: _steps.isEmpty ? .3 : 1, child: round(Ic.rotateCcw, tr('Undo (Z)', 'Deshacer (Z)'), _steps.isEmpty ? null : undo)),
      ]),
    );
  }

  Widget _dots() {
    final ids = _all.toList();
    final here = finished ? null : _card.card.id;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final id in ids)
        AnimatedContainer(
          duration: Mo.slow,
          curve: Mo.settle,
          width: id == here ? 18 : 6,
          height: 6,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(color: id == here ? C.text : (_done.contains(id) ? (_stumbled.contains(id) ? Color.lerp(dotInk(_tone), C.s2, .55) : dotInk(_tone)) : (_stumbled.contains(id) ? C.ghost : (C.light ? C.s7 : C.active))), borderRadius: BorderRadius.circular(R.pill)),
        ),
    ]);
  }

  Widget _round(bool phone) {
    return LayoutBuilder(builder: (context, box) {
      if (finished) return const SizedBox.shrink();
      final w = min(box.maxWidth - (phone ? 32 : 96), 660.0);
      final h = min(box.maxHeight - (phone ? 124 : 150), phone ? 560.0 : 430.0).clamp(160.0, 560.0);
      final left = _queue.length - _i;
      return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        SizedBox(
          width: w,
          height: h + 22,
          child: AnimatedBuilder(
            animation: Listenable.merge([_in, _go]),
            builder: (context, _) {
              if (finished) return const SizedBox.shrink();
              final rise = _leaving ? Mo.settle.transform(_go.value) : 0.0;
              return Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
                for (var k = min(2, left - 1); k >= 1; k--)
                  Positioned(
                    top: 5.0 * (k - rise),
                    child: Transform.rotate(
                      angle: (k == 1 ? -.013 : .017) * (k == 1 ? 1 - rise : 1),
                      child: Container(width: w, height: h, decoration: _under(k)),
                    ),
                  ),
                _moving(w, h, phone),
              ]);
            },
          ),
        ),
        SizedBox(height: phone ? Sp.md : Sp.xl),
        SizedBox(width: w, height: phone ? 64 : 52, child: _answers(phone)),
        if (!phone) ...[
          const SizedBox(height: Sp.md),
          SizedBox(height: 22, child: _hint()),
        ],
      ]);
    });
  }

  Widget _moving(double w, double h, bool phone) {
    final go = Mo.exit.transform(_go.value);
    final at = _drag + Offset(_out.dx * w * 1.15, _out.dy * h * .9) * go;
    final tilt = (_drag.dx / w * .1) + _out.dx * .12 * go;
    final arrive = _in.value.clamp(0.0, 1.2);
    return Opacity(
      opacity: (1 - go * go).clamp(0.0, 1.0),
      child: Transform.translate(
        offset: at + Offset(0, 11 * (1 - arrive)),
        child: Transform.rotate(
          angle: tilt,
          child: Transform.scale(
            scale: .955 + .045 * arrive,
            child: SizedBox(
              width: w,
              height: h,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _turn(d.localPosition, Size(w, h)),
                onHorizontalDragStart: _turned ? (_) => _home.stop() : null,
                onHorizontalDragUpdate: _turned ? (d) => setState(() => _drag += Offset(d.delta.dx, d.delta.dy * .3)) : null,
                onHorizontalDragEnd: _turned ? (d) => _dragEnd(d, w) : null,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: AnimatedBuilder(
                    animation: _flip,
                    builder: (_, _) {
                      final a = _flip.value * pi;
                      final back = a > pi / 2;
                      return _solid(a, w, h, _face(back, phone));
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _corner = R.md;

  Paper _p = Paper.now;

  BoxDecoration _under(int k) => BoxDecoration(
        color: _p.under(k),
        borderRadius: BorderRadius.circular(_corner),
        border: Border.all(color: _p.line),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: C.light ? .07 : .25), blurRadius: 10, offset: const Offset(0, 4))],
      );

  Widget _solid(double a, double w, double h, Widget face) {
    final up = sin(a.clamp(0.0, pi));
    final turn = a > pi / 2 ? a - pi : a;
    final edge = Color.lerp(_p.fill, Colors.black, .22)!;
    final squash = max(.06, cos(a).abs());
    final ax = _axis.dx, ay = _axis.dy;
    final flat = Matrix4.identity()
      ..setEntry(0, 0, squash + (1 - squash) * ax * ax)
      ..setEntry(1, 1, squash + (1 - squash) * ay * ay)
      ..setEntry(0, 1, (1 - squash) * ax * ay)
      ..setEntry(1, 0, (1 - squash) * ax * ay);
    final moving = up > .001;
    final lean = turn < 0 ? -1.0 : 1.0;
    return Transform.scale(
      scale: 1 + .035 * up,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: Transform(
            alignment: Alignment.center,
            transform: flat,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(_corner),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: C.light ? .1 + .05 * up : .26 + .16 * up), blurRadius: 22 + 34 * up, spreadRadius: -8 - 6 * up, offset: Offset(0, 10 + 26 * up))],
              ),
            ),
          ),
        ),
        if (moving)
          for (var k = 5; k >= 1; k--)
            Positioned.fill(
              child: Transform(
                alignment: Alignment.center,
                transform: _spin(turn, back: k * 1.1),
                child: DecoratedBox(decoration: BoxDecoration(color: edge, borderRadius: BorderRadius.circular(_corner))),
              ),
            ),
        Positioned.fill(
          child: Transform(
            alignment: Alignment.center,
            transform: _spin(turn),
            child: Stack(fit: StackFit.expand, children: [
              face,
              if (moving)
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_corner),
                      gradient: LinearGradient(
                        begin: Alignment(ay * lean, -ax * lean),
                        end: Alignment(-ay * lean, ax * lean),
                        stops: const [0, .6, .6, 1],
                        colors: [Colors.black.withValues(alpha: (C.light ? .13 : .3) * up), Colors.black.withValues(alpha: 0), Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: (C.light ? .5 : .1) * up)],
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }

  Matrix4 _spin(double a, {double back = 0}) {
    final c = cos(a), s = sin(a), x = _axis.dx, y = _axis.dy;
    final m = Matrix4.identity()
      ..setEntry(3, 2, .0011)
      ..multiply(Matrix4(
        c + x * x * (1 - c), x * y * (1 - c), -y * s, 0,
        x * y * (1 - c), c + y * y * (1 - c), x * s, 0,
        y * s, -x * s, c, 0,
        0, 0, 0, 1,
      ));
    if (back != 0) m.multiply(Matrix4.translationValues(0, 0, back));
    return m;
  }

  Widget _face(bool back, bool phone) {
    final c = _card;
    final size = c.card.question.length > 160 ? Fs.lg : (c.card.question.length > 70 ? Fs.xl : Fs.x2);
    final pull = _turned ? (_drag.dx / 120).clamp(-1.0, 1.0) : 0.0;
    final place = [if (c.subject != null) c.subject!.name, if (c.topic != null) c.topic!.name else if (c.subject == null) c.note.title].join(' · ');
    return PaperSheet(
      paper: _p,
      r: _corner,
      shadow: false,
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.lg + 2, Sp.xl, Sp.xl),
      child: Column(children: [
        SizedBox(
          height: 24,
          child: Row(children: [
            if (c.subject != null) ...[Container(width: 8, height: 8, decoration: BoxDecoration(color: dotInk(pigment(Color(c.subject!.color))), shape: BoxShape.circle)), const SizedBox(width: Sp.sm)],
            Expanded(child: Text(place, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: _p.soft))),
            const SizedBox(width: Sp.md),
            if (pull != 0)
              Opacity(opacity: pull.abs(), child: Text(gradeNames[pull > 0 ? 2 : 0], style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: _p.ink)))
            else if (_memory == null)
              Text(tr('New', 'Nueva'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: _p.soft))
            else
              CardStrength(_memory, color: _p.ink, off: _p.ink.withValues(alpha: .24)),
          ]),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (_, b) => EdgeFade(
              top: 20,
              bottom: 28,
              child: SingleChildScrollView(
                key: ValueKey(back),
                padding: const EdgeInsets.symmetric(vertical: Sp.md),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: max(0, b.maxHeight - Sp.xl - 1), minWidth: b.maxWidth),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (c.card.gap)
                      CardText.of(c.card, size: size, open: back, tone: _tone, color: _p.ink)
                    else if (back) ...[
                      CardText(c.card.question, size: Fs.md, color: _p.soft),
                      Padding(padding: const EdgeInsets.symmetric(vertical: Sp.lg), child: Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < 3; i++) Container(width: 3, height: 3, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: _p.soft, shape: BoxShape.circle))])),
                      CardText(c.card.answer, size: c.card.answer.length > 160 ? Fs.lg : (c.card.answer.length > 70 ? Fs.xl : Fs.x2), color: _p.ink),
                    ] else
                      CardText(c.card.question, size: size, color: _p.ink),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _answers(bool phone) => AnimatedSwitcher(
        duration: Mo.base,
        reverseDuration: const Duration(milliseconds: 90),
        switchInCurve: Mo.enter,
        switchOutCurve: Mo.exit,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: c)),
        child: _turned
            ? Row(key: const ValueKey('grades'), children: [
                for (final g in Grade.values) ...[
                  if (g.index > 0) const SizedBox(width: Sp.sm),
                  Expanded(child: _GradeBtn(name: gradeNames[g.index], gap: _gap(g), main: g == Grade.good, onTap: () => _rate(g))),
                ],
              ])
            : Center(key: const ValueKey('show'), child: SizedBox(width: phone ? double.infinity : 220, height: phone ? 52 : 44, child: _ShowBtn(onTap: _turn))),
      );

  String _gap(Grade g) {
    final now = DateTime.now();
    return g == Grade.again ? tr('now', 'ahora') : gapText(Srs.capDays(Srs.intervals(_memory, now)[g.index], now, _card.examDay(now)));
  }

  Widget _hint() {
    Widget t(String s) => Text(s, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: C.dim));
    const gap = SizedBox(width: 6);
    return Row(mainAxisSize: MainAxisSize.min, children: _turned
        ? [for (var i = 1; i <= 4; i++) ...[Kbd('$i'), gap], t(tr('to answer,', 'para responder,')), gap, Kbd(tr('Space', 'Espacio')), gap, t(tr('is Good', 'es Bien'))]
        : [Kbd(tr('Space', 'Espacio')), gap, t(tr('to turn it, or tap where you like', 'para girarla, o toca donde quieras'))]);
  }

  Widget _end(bool phone) {
    final clean = _all.length - _stumbled.length;
    final more = widget.more?.call();
    final due = <int>[for (final m in _now.values) if (m != null) max(1, calDays(DateTime.now(), m.due))];
    final next = due.isEmpty ? null : due.reduce(min);
    final n = next == null ? 0 : due.where((d) => d == next).length;
    var o = 0;
    TextSpan grey(String t) => TextSpan(text: t, style: SentenceText.grey);
    InlineSpan fact(IconData i, String t) => WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: i, text: t, tint: C.text2, order: o++));
    final min_ = (_seconds / 60).round();
    return Center(
      key: const ValueKey('end'),
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 600 ? M.side : Sp.xl, vertical: Sp.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
              for (final (i, id) in _all.take(120).indexed)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: reduceMotion ? Duration.zero : Duration(milliseconds: 260 + i * 22),
                  curve: Mo.pop,
                  builder: (_, v, _) => Transform.scale(scale: v, child: Container(width: 14, height: 14, decoration: BoxDecoration(color: _stumbled.contains(id) ? Color.lerp(dotInk(_endTone), C.s2, .65) : dotInk(_endTone), shape: BoxShape.circle))),
                ),
            ]),
            const SizedBox(height: Sp.xl),
            Text(clean == _all.length ? tr('All of them, first time', 'Todas, a la primera') : tr('Done for now', 'Hecho por ahora'), style: TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.15, color: C.text)),
            const SizedBox(height: Sp.md),
            SentenceText([
              grey(tr('You went through ', 'Has pasado ')),
              fact(Ic.cards, _all.length == 1 ? tr('1 card', '1 tarjeta') : tr('${_all.length} cards', '${_all.length} tarjetas')),
              grey(min_ < 1 ? tr(' in under a minute', ' en menos de un minuto') : tr(' in $min_ min', ' en $min_ min')),
              if (clean < _all.length) ...[grey(tr('; ', '; ')), fact(Ic.circleCheck, '$clean'), grey(tr(' came out first time', clean == 1 ? ' salió a la primera' : ' salieron a la primera'))],
              grey('. '),
              if (next != null) ...[
                grey(n == 1 ? tr('The next one comes back ', 'La próxima vuelve ') : tr('The next $n come back ', 'Las próximas $n vuelven ')),
                fact(Ic.calendar, next == 1 ? tr('tomorrow', 'mañana') : tr('in $next days', 'en $next días')),
                grey('.'),
              ],
            ]),
            const SizedBox(height: Sp.xl),
            Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [
              Btn(tr('Finish', 'Terminar'), primary: true, pill: true, onTap: widget.onClose),
              if (more != null && more.cards.isNotEmpty)
                Btn(tr('${more.cards.length} more', '${more.cards.length} más'), icon: Ic.cards, pill: true, fill: pageFill(context), onTap: () {
                  setState(() {
                    _queue = [...more.cards];
                    _all
                      ..clear()
                      ..addAll([for (final c in _queue) c.card.id]);
                    _now
                      ..clear()
                      ..addAll({for (final c in _queue) c.card.id: c.memory});
                    _done.clear();
                    _stumbled.clear();
                    _steps.clear();
                    _seconds = 0;
                    _i = 0;
                    _reset();
                  });
                  _focus.requestFocus();
                }),
            ]),
          ]),
        ),
      ),
    );
  }
}

class CardText extends StatelessWidget {
  CardText(this.text, {super.key, this.size = Fs.xl, Color? color, this.align = TextAlign.center, this.card, this.open = false, this.tone}) : color = color ?? C.text;

  CardText.of(Flashcard c, {Key? key, double size = Fs.xl, TextAlign align = TextAlign.center, bool open = false, Color? tone, Color? color}) : this(c.question, key: key, size: size, align: align, card: c, open: open, tone: tone, color: color);

  final TextAlign align;
  final Flashcard? card;
  final bool open;
  final Color? tone;
  final String text;
  final double size;
  final Color color;

  static final _rich = RegExp(r'[*_`$\[\]!|~#>\n-]|==');

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(fontSize: size, fontWeight: size >= Fs.xl ? FontWeight.w600 : FontWeight.w500, height: 1.35, letterSpacing: size >= Fs.xl ? -.4 : Fs.track, color: color);
    final hole = card?.filled?.$2;
    final marked = hole == null ? text : cardQuestion(card!, _hole);
    if (!_rich.hasMatch('$marked${hole ?? ''}')) {
      if (hole == null) return Text(text, textAlign: align, style: base);
      final parts = marked.split(_hole);
      return Text.rich(
        TextSpan(children: [
          for (final (i, x) in parts.indexed) ...[if (i > 0) _blank(hole, base), TextSpan(text: x)],
        ]),
        textAlign: align,
        style: base,
      );
    }
    final text_ = hole != null && open && _rich.hasMatch(hole) ? marked.replaceAll(_hole, '**$hole**') : marked;
    if (RegExp(r'^\$([^$\n]+)\$$').firstMatch(text_.trim()) case final m?) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: align == TextAlign.start ? Alignment.centerLeft : Alignment.center,
        child: Math.tex(m[1]!, mathStyle: MathStyle.text, textStyle: base, onErrorFallback: (_) => Text(text_, style: base)),
      );
    }
    final st = mdStyle(context);
    return MarkdownBody(
      key: ValueKey((open, hole, tone)),
      data: prepRich(text_),
      softLineBreak: true,
      builders: {'pre': RichBlockBuilder(styleSheet: st), 'math': color == C.text ? InlineMathBuilder() : _InkMath(color), ...InkBuilder.both(), if (hole != null) 'hole': _HoleBuilder((s) => _blank(hole, s.merge(base)))},
      inlineSyntaxes: [InlineMathSyntax(), MarkSyntax(), if (hole != null) _HoleSyntax(open ? hole : gapBlank)],
      imageBuilder: (uri, title, alt) => noteImage(context, uri, title, alt),
      styleSheet: (color == C.text ? st : _inked(st)).copyWith(p: base, listBullet: base.copyWith(color: C.muted), textAlign: align == TextAlign.start || text.contains(RegExp(r'^\s*[-*\d]', multiLine: true)) ? WrapAlignment.start : WrapAlignment.center),
    );
  }

  MarkdownStyleSheet _inked(MarkdownStyleSheet st) {
    TextStyle? ink(TextStyle? x) => x?.copyWith(color: color);
    return st.copyWith(
      strong: ink(st.strong),
      em: ink(st.em),
      del: ink(st.del),
      h1: ink(st.h1),
      h2: ink(st.h2),
      h3: ink(st.h3),
      h4: ink(st.h4),
      blockquote: ink(st.blockquote),
      tableHead: ink(st.tableHead),
      tableBody: ink(st.tableBody),
      a: st.a?.copyWith(color: color, decoration: TextDecoration.underline),
      code: st.code?.copyWith(color: color, backgroundColor: color.withValues(alpha: .1)),
    );
  }

  InlineSpan _blank(String hole, TextStyle base) {
    final t = tone ?? C.text2;
    if (open) return TextSpan(text: hole, style: base.copyWith(fontWeight: FontWeight.w700, color: color, decoration: TextDecoration.underline, decorationStyle: ui.TextDecorationStyle.dotted, decorationColor: dotInk(t)));
    final n = (hole.length * .62).round().clamp(4, 14);
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Semantics(
        label: tr('blank', 'hueco'),
        child: Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < n; i++) Container(width: size * .24, height: size * .24, margin: EdgeInsets.symmetric(horizontal: size * .07), decoration: BoxDecoration(color: dotInk(t), shape: BoxShape.circle))]),
      ),
    );
  }
}

class _InkMath extends InlineMathBuilder {
  _InkMath(this.color);
  final Color color;

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) {
    final style = (parentStyle ?? preferredStyle ?? const TextStyle()).copyWith(color: color);
    return Text.rich(TextSpan(children: [WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: InlineMath(element.textContent, style: style, fallback: '\$${element.textContent}\$'))]));
  }
}

String cardQuestion(Flashcard c, [String blank = gapBlank]) {
  final src = c.source, hole = c.filled?.$2;
  if (src == null || hole == null) return c.question;
  final same = hole.toLowerCase();
  bool free(int at) => [r'$', '`'].every((x) => x.allMatches(src.substring(0, at)).length.isEven);
  return src.replaceAllMapped(gapMark, (m) => m[1]!.trim().toLowerCase() == same && free(m.start) ? blank : m[1]!.trim());
}

const _hole = '\uE000';

class _HoleSyntax extends md.InlineSyntax {
  _HoleSyntax(this.text) : super(_hole);
  final String text;

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('hole', text));
    return true;
  }
}

class _HoleBuilder extends MarkdownElementBuilder {
  _HoleBuilder(this.span);
  final InlineSpan Function(TextStyle style) span;

  @override
  Widget? visitElementAfterWithContext(BuildContext context, md.Element element, TextStyle? preferredStyle, TextStyle? parentStyle) => Text.rich(TextSpan(children: [span(parentStyle ?? preferredStyle ?? const TextStyle())]));
}

class CardStrength extends StatelessWidget {
  CardStrength(this.memory, {super.key, Color? color, this.off}) : color = color ?? C.text2;
  final CardMemory? memory;
  final Color color;

  final Color? off;

  static final names = [tr('New', 'Nueva'), tr('Just started', 'Recién empezada'), tr('Settling', 'Asentándose'), tr('Solid', 'Firme'), tr('Yours for good', 'Ya es tuya')];

  @override
  Widget build(BuildContext context) {
    final l = memory?.level ?? 0;
    return Tooltip(
      message: names[l],
      waitDuration: const Duration(milliseconds: 300),
      child: SizedBox(width: 32, height: 16, child: Center(
          child: off == null
              ? DotTrack.count(l, 4, color: color)
              : Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (var i = 0; i < 4; i++) Container(width: 5, height: 5, decoration: BoxDecoration(color: i < l ? color : off, shape: BoxShape.circle))]),
        )),
    );
  }
}

Color? pageFill(BuildContext context) => C.light && MediaQuery.sizeOf(context).width < 600 ? M.card : null;

Color get _onMain => C.light ? const Color(0x24FFFFFF) : const Color(0x14000000);

class _GradeBtn extends StatelessWidget {
  const _GradeBtn({required this.name, required this.gap, required this.onTap, this.main = false});
  final String name;
  final String gap;
  final bool main;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.lg,
        scale: .97,
        color: main ? C.primary : (pageFill(context) ?? (C.light ? C.fill : C.s6)),
        hoverColor: main ? _onMain : C.hover,
        builder: (_) => SizedBox.expand(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                Text(name, maxLines: 1, style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, height: 1.2, color: main ? C.onPrimary : C.text)),
                const SizedBox(height: 2),
                Text(gap, maxLines: 1, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, height: 1.2, color: main ? C.onPrimary.withValues(alpha: .66) : C.faint, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
          ),
        ),
      );
}

class _ShowBtn extends StatelessWidget {
  const _ShowBtn({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.pill,
        scale: .97,
        color: C.primary,
        hoverColor: _onMain,
        builder: (_) => Center(child: Text(tr('Show answer', 'Ver respuesta'), style: TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w700, color: C.onPrimary))),
      );
}
