import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../app/lang.dart';
import '../../data/models.dart';
import '../../data/vault.dart';
import '../../logic/flashcards.dart';
import '../common.dart';
import '../dots.dart';
import '../focus/focus_view.dart' show FocusController;
import '../kit.dart';
import '../mascot.dart';
import '../notes/md_blocks.dart';
import '../notes/md_extras.dart' show noteImage;
import '../notes/notes_view.dart' show mdStyle;
import '../study/cards_session.dart' show gapText, gradeNames;
import '../voice/speech.dart';
import 'tiqo_mind.dart' show TiqoPile;

/// Una vuelta de tarjetas con Tiqo: él pregunta, tú enseñas la respuesta y dices qué tal.
class TiqoRound extends ChangeNotifier {
  TiqoRound(this.pile, {this.onMood}) : _queue = [...pile.cards] {
    total = _queue.length;
  }
  final TiqoPile pile;
  final void Function(TiqoMood m, [int ms])? onMood;
  final List<DeckCard> _queue;
  late final int total;
  final _memory = <String, CardMemory?>{};
  final _missed = <String>{};
  int _i = 0;
  int done = 0;
  int streak = 0;
  int best = 0;
  bool shown = false;
  int _answers = 0;
  int _seconds = 0;
  DateTime _since = DateTime.now();
  bool _logged = false;

  int rest = 0;
  bool offerRest = false;
  Timer? _timer;
  String cheer = '';

  static const restEvery = 20;

  bool get finished => _i >= _queue.length;
  DeckCard get card => _queue[_i];
  int get left => total - done;
  int _slow = 0;
  int get firstTry => done - _slow;
  CardMemory? get memory => _memory.containsKey(card.card.id) ? _memory[card.card.id] : card.memory;

  String get summary => tr('$done ${done == 1 ? 'card' : 'cards'} of ${pile.title}, $firstTry at the first try', '$done ${done == 1 ? 'tarjeta' : 'tarjetas'} de ${pile.title}, $firstTry a la primera');

  void sayQuestion() {
    if (!finished) unawaited(TiqoVoice.say(card.card.question));
  }

  void show() {
    if (finished || shown || rest > 0) return;
    shown = true;
    if (TiqoVoice.on) unawaited(TiqoVoice.say(card.card.answer));
    notifyListeners();
  }

  void rate(Grade g) {
    if (finished || !shown || rest > 0) return;
    final c = card, id = c.card.id, now = DateTime.now();
    _seconds += min(60, now.difference(_since).inSeconds);
    _since = now;
    if (pile.keep) _memory[id] = Deck.rate(Vault.instance, c, memory, g, now);
    _answers++;
    cheer = '';
    if (g == Grade.again) {
      _missed.add(id);
      _queue.insert(min(_queue.length, _i + 1 + min(4, _queue.length - _i - 1)), c);
      streak = 0;
      onMood?.call(TiqoMood.think, 1400);
      if (_queue.where((x) => x.card.id == id).length > 3) cheer = tr('This one resists. Say it out loud once.', 'Esta se resiste. Dila una vez en voz alta.');
    } else {
      done++;
      if (_missed.contains(id)) _slow++;
      streak++;
      best = max(best, streak);
      if (streak % 5 == 0) {
        cheer = tr('$streak in a row!', '¡$streak seguidas!');
        onMood?.call(streak % 10 == 0 ? TiqoMood.dance : TiqoMood.proud, 2200);
        MascotCheer.fire();
      } else {
        onMood?.call(TiqoMood.happy, 1000);
      }
    }
    _i++;
    shown = false;
    offerRest = !finished && _answers % restEvery == 0;
    if (finished) {
      _log();
      onMood?.call(firstTry == total ? TiqoMood.dance : TiqoMood.proud, 3200);
      MascotCheer.fire();
    } else if (TiqoVoice.on) {
      sayQuestion();
    }
    notifyListeners();
  }

  void takeRest([int secs = 60]) {
    offerRest = false;
    rest = secs;
    onMood?.call(TiqoMood.stretch, secs * 1000);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      rest--;
      if (rest <= 0) return back();
      notifyListeners();
    });
    notifyListeners();
  }

  void back() {
    _timer?.cancel();
    rest = 0;
    _since = DateTime.now();
    onMood?.call(TiqoMood.wave, 1200);
    notifyListeners();
  }

  /// El rato cuenta como estudio de su asignatura, salvo que ya lo esté contando el foco.
  void _log() {
    if (_logged) return;
    _logged = true;
    final s = pile.subject, m = (_seconds / 60).round();
    if (s == null || m == 0 || FocusController.instance.running) return;
    final k = dayKey(DateTime.now());
    s.log[k] = (s.log[k] ?? 0) + m;
    Future.microtask(() => Vault.instance.saveSubject(s));
  }

  void leave() {
    _timer?.cancel();
    _log();
  }
}

/// Texto con marcas, fórmulas e imágenes, del tamaño que haga falta.
class TiqoRich extends StatelessWidget {
  const TiqoRich(this.text, {super.key, this.style, this.selectable = false});
  final String text;
  final TextStyle? style;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final st = mdStyle(context);
    return MarkdownBody(
      data: prepRich(text),
      selectable: selectable,
      softLineBreak: true,
      styleSheet: style == null ? st : st.copyWith(p: style),
      builders: {'pre': RichBlockBuilder(styleSheet: st), 'math': InlineMathBuilder()},
      inlineSyntaxes: [InlineMathSyntax()],
      imageBuilder: (uri, title, alt) => noteImage(context, uri, title, alt),
    );
  }
}

class TiqoStudyView extends StatefulWidget {
  const TiqoStudyView({super.key, required this.round, required this.onClose, required this.onFocus});
  final TiqoRound round;
  final VoidCallback onClose;
  final VoidCallback onFocus;

  @override
  State<TiqoStudyView> createState() => _TiqoStudyViewState();
}

class _TiqoStudyViewState extends State<TiqoStudyView> {
  final _focus = FocusNode();
  TiqoRound get r => widget.round;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _rate(Grade g) {
    haptic(g == Grade.easy);
    r.rate(g);
  }

  void _main() {
    haptic();
    if (r.finished) return widget.onClose();
    if (r.rest > 0) return r.back();
    r.shown ? r.rate(Grade.good) : r.show();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent || !n.hasPrimaryFocus && e.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.enter) {
      _main();
      return KeyEventResult.handled;
    }
    final i = switch (e.character) { '1' => 0, '2' => 1, '3' => 2, '4' => 3, _ => -1 };
    if (i < 0 || r.finished || r.rest > 0) return KeyEventResult.ignored;
    r.shown ? _rate(Grade.values[i]) : r.show();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _focus,
        onKeyEvent: _key,
        child: ListenableBuilder(
          listenable: r,
          builder: (context, _) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _head(),
            const SizedBox(height: Sp.md),
            Flexible(
              child: AnimatedSize(
                duration: reduceMotion ? Duration.zero : Mo.panel,
                curve: Mo.enter,
                alignment: Alignment.topCenter,
                child: r.finished ? _end() : (r.rest > 0 ? _resting() : _card()),
              ),
            ),
            const SizedBox(height: Sp.md),
            _foot(),
          ]),
        ),
      );

  Widget _head() {
    final color = r.pile.subject == null ? C.violet : Color(r.pile.subject!.color);
    return Row(children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
      const SizedBox(width: Sp.sm),
      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 150), child: Text(r.pile.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2))),
      if (!r.pile.keep) ...[const SizedBox(width: Sp.sm), Text(tr('Practice', 'Práctica'), style: const TextStyle(fontSize: Fs.xs, color: C.faint))],
      const SizedBox(width: Sp.md),
      Expanded(child: DotTrack.count(r.done, r.total, color: color)),
      const SizedBox(width: Sp.md),
      Text('${r.done}/${r.total}', style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
    ]);
  }

  Widget _box({required Widget child, VoidCallback? onTap}) {
    final box = Container(
      constraints: const BoxConstraints(minHeight: 132),
      width: double.infinity,
      decoration: BoxDecoration(color: MediaQuery.sizeOf(context).width < 600 ? C.s6 : C.s3, borderRadius: BorderRadius.circular(R.lg)),
      child: child,
    );
    return onTap == null ? box : Pressable(onTap: onTap, child: box);
  }

  Widget _card() {
    final c = r.card.card;
    return _box(
      onTap: r.shown ? null : _main,
      child: EdgeFade(
        top: 0,
        bottom: 32,
        child: SingleChildScrollView(
          key: ValueKey('${c.id}${r._i}'),
          padding: const EdgeInsets.all(Sp.lg),
          child: Entrance(
            offset: 10,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (r.cheer.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: Sp.sm), child: Text(r.cheer, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.amber))),
              TiqoRich(c.question, style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text, height: 1.4)),
              if (r.shown)
                Entrance(
                  offset: 8,
                  child: Padding(
                    padding: const EdgeInsets.only(top: Sp.md),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Container(height: 1, margin: const EdgeInsets.only(bottom: Sp.md), color: C.line),
                      TiqoRich(c.answer, style: const TextStyle(fontSize: Fs.base, fontWeight: FontWeight.w500, color: C.text2, height: 1.45)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _resting() => _box(
        child: Padding(
          padding: const EdgeInsets.all(Sp.lg),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Stand up and stretch with me', 'Levántate y estírate conmigo'), style: const TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text)),
            const SizedBox(height: Sp.xs),
            Text(tr('Look at something far away. The cards will wait.', 'Mira algo que esté lejos. Las tarjetas esperan.'), style: const TextStyle(fontSize: Fs.sm, color: C.faint, height: 1.4)),
            const SizedBox(height: Sp.lg),
            Row(children: [
              Expanded(child: DotTrack(1 - r.rest / 60, color: C.teal)),
              const SizedBox(width: Sp.md),
              Text('${r.rest} s', style: const TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: C.text2, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ]),
        ),
      );

  Widget _end() {
    final all = r.firstTry == r.total;
    return _box(
      child: Padding(
        padding: const EdgeInsets.all(Sp.lg),
        child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(all ? tr('All of them, first try', 'Todas a la primera') : tr('That\'s the lot', 'Ya están todas'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
          const SizedBox(height: Sp.md),
          Wrap(spacing: Sp.xl, runSpacing: Sp.sm, children: [
            for (final (n, label) in [
              (r.done, r.done == 1 ? tr('card', 'tarjeta') : tr('cards', 'tarjetas')),
              (r.firstTry, tr('first try', 'a la primera')),
              (r.best, tr('in a row', 'seguidas')),
            ])
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CountUp(n, style: const TextStyle(fontSize: Fs.x2, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.5)),
                Text(label, style: const TextStyle(fontSize: Fs.xs, color: C.faint)),
              ]),
          ]),
        ]),
      ),
    );
  }

  Widget _foot() {
    if (r.finished) {
      return Row(children: [
        Expanded(child: _Grade(label: tr('Focus 25 min', 'Foco 25 min'), onTap: widget.onFocus)),
        const SizedBox(width: Sp.sm),
        Expanded(child: _Grade(label: tr('Done', 'Listo'), main: true, onTap: widget.onClose)),
      ]);
    }
    if (r.rest > 0) return _Grade(label: tr('Back to it', 'Seguir'), main: true, onTap: _main);
    if (!r.shown) {
      return Row(children: [
        if (r.offerRest) ...[Expanded(child: _Grade(label: tr('A minute off', 'Un minuto libre'), onTap: r.takeRest)), const SizedBox(width: Sp.sm)],
        Expanded(child: _Grade(label: tr('Show the answer', 'Ver la respuesta'), main: true, onTap: _main)),
      ]);
    }
    if (!r.pile.keep) {
      return Row(children: [
        Expanded(child: _Grade(label: tr('Not yet', 'Aún no'), color: C.late, onTap: () => _rate(Grade.again))),
        const SizedBox(width: Sp.sm),
        Expanded(child: _Grade(label: tr('I knew it', 'Me la sabía'), color: C.green, onTap: () => _rate(Grade.good))),
      ]);
    }
    final days = Srs.intervals(r.memory, DateTime.now()), exam = r.card.examDay(DateTime.now());
    return Row(children: [
      for (final g in Grade.values) ...[
        if (g.index > 0) const SizedBox(width: Sp.sm),
        Expanded(
          child: _Grade(
            label: gradeNames[g.index],
            sub: g == Grade.again ? tr('in a bit', 'en un rato') : gapText(Srs.capDays(days[g.index], DateTime.now(), exam)),
            color: const [C.late, C.sand, C.green, C.blue][g.index],
            onTap: () => _rate(g),
          ),
        ),
      ],
    ]);
  }
}

class _Grade extends StatelessWidget {
  const _Grade({required this.label, required this.onTap, this.sub, this.color, this.main = false});
  final String label;
  final String? sub;
  final Color? color;
  final bool main;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: sub == null ? label : '$label, $sub',
        excludeSemantics: true,
        child: Hover(
          onTap: onTap,
          r: R.md,
          color: main ? C.primary : C.s7,
          hoverColor: main ? C.lineSoft : kHover,
          scale: .97,
          builder: (h) => SizedBox(
            height: sub == null ? 44 : 52,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.xs),
                child: FitText(label, minScale: .8, align: Alignment.center, style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: main ? C.onPrimary : (color ?? C.text))),
              ),
              if (sub != null) Text(sub!, maxLines: 1, style: const TextStyle(fontSize: Fs.xxs, fontWeight: FontWeight.w500, color: C.faint, height: 1.3)),
            ]),
          ),
        ),
      );
}
