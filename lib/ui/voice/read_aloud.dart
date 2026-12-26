import 'dart:async';

import 'package:flutter/material.dart';

import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/vault.dart';
import '../../logic/spoken.dart';
import '../kit.dart';
import '../mascot.dart';
import '../notes/ref_things.dart';
import 'speech.dart';

export '../../logic/spoken.dart' show SpokenPart, spokenLang, spokenParts;

String? spokenName(String kind, String id) {
  final v = Vault.instance;
  return switch (kind) {
    'book' => v.books[id]?.title,
    'db' => v.dbs[id]?.name,
    'sketch' || 'board' => v.boards[id]?.title ?? v.sketches[id]?.title,
    _ => refThing(kind, id)?.name,
  };
}

class ReadAloud extends ChangeNotifier {
  ReadAloud._();
  static final instance = ReadAloud._();

  String? note;
  List<SpokenPart> parts = const [];
  int at = 0;
  bool playing = false;
  String _lang = 'en';
  int _run = 0;

  bool get active => note != null;
  SpokenPart? get now => active && at < parts.length ? parts[at] : null;
  bool reads(String id) => note == id;

  bool start(String id, String text, {int from = 0, int? to}) {
    final p = spokenParts(text, from: from, to: to, nameOf: spokenName);
    if (p.isEmpty || !TiqoVoice.can) return false;
    note = id;
    parts = p;
    at = 0;
    _lang = spokenLang(p.map((x) => x.text).join(' '));
    unawaited(_go());
    return true;
  }

  Future<void> _go() async {
    final me = ++_run;
    playing = true;
    notifyListeners();
    while (at < parts.length) {
      final whole = await TiqoVoice.sayText(parts[at].text, lang: _lang, next: at + 1 < parts.length ? parts[at + 1].text : null);
      if (me != _run) return;
      if (!whole) {
        playing = false;
        return notifyListeners();
      }
      at++;
      if (at < parts.length) notifyListeners();
    }
    stop();
  }

  void toggle() {
    if (!active) return;
    if (!playing) return unawaited(_go());
    _run++;
    playing = false;
    unawaited(TiqoVoice.hush());
    notifyListeners();
  }

  void skip(int by) {
    if (!active) return;
    at = (at + by).clamp(0, parts.length - 1);
    if (playing) {
      unawaited(_go());
    } else {
      notifyListeners();
    }
  }

  void stop() {
    if (!active) return;
    _run++;
    final was = playing;
    note = null;
    parts = const [];
    at = 0;
    playing = false;
    if (was && TiqoVoice.speaking.value) unawaited(TiqoVoice.hush());
    notifyListeners();
  }
}

class SpokenBlock extends StatelessWidget {
  const SpokenBlock({super.key, required this.note, required this.start, required this.child});
  final String note;
  final int Function() start;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ReadAloud.instance,
        child: child,
        builder: (_, child) {
          final r = ReadAloud.instance, on = r.reads(note) && r.now?.start == start();
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: -10,
              right: -10,
              top: -2,
              bottom: -2,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  duration: reduceMotion ? Duration.zero : Mo.base,
                  curve: Mo.ease,
                  opacity: on ? 1 : 0,
                  child: DecoratedBox(decoration: BoxDecoration(color: C.veil(.07), borderRadius: BorderRadius.circular(R.sm))),
                ),
              ),
            ),
            child!,
          ]);
        },
      );
}

class ReadAloudBar extends StatelessWidget {
  const ReadAloudBar({super.key, required this.note});
  final String note;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ReadAloud.instance,
        builder: (context, _) {
          final r = ReadAloud.instance, on = r.reads(note);
          return AnimatedSwitcher(
            duration: reduceMotion ? Duration.zero : Mo.base,
            switchInCurve: Mo.enter,
            switchOutCurve: Mo.ease,
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a), child: c)),
            child: !on
                ? const SizedBox.shrink()
                : Container(
                    key: const ValueKey('reading'),
                    padding: const EdgeInsets.fromLTRB(Sp.sm, 4, 4, 4),
                    decoration: BoxDecoration(color: C.s5, borderRadius: BorderRadius.circular(R.pill), border: Border.all(color: C.line), boxShadow: Sh.float),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                      if (mascotOn) ...[ExcludeSemantics(child: Mascot(size: 30, mood: r.playing ? TiqoMood.talk : TiqoMood.idle)), const SizedBox(width: 6)],
                      Text('${r.at + 1} / ${r.parts.length}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                      const SizedBox(width: 6),
                      IconBtn(SolarIconsOutline.skipPrevious, tip: tr('Previous paragraph', 'Párrafo anterior'), onTap: r.at == 0 ? null : () => r.skip(-1)),
                      IconBtn(r.playing ? IcF.pause : IcF.play, tip: r.playing ? tr('Pause', 'Pausa') : tr('Keep reading', 'Seguir leyendo'), color: C.text, onTap: r.toggle),
                      IconBtn(Ic.skipForward, tip: tr('Next paragraph', 'Párrafo siguiente'), onTap: r.at >= r.parts.length - 1 ? null : () => r.skip(1)),
                      IconBtn(Ic.x, tip: tr('Stop reading', 'Dejar de leer'), onTap: r.stop),
                      ]),
                      ValueListenableBuilder(
                        valueListenable: TiqoVoice.trouble,
                        builder: (_, t, _) => t == null
                            ? const SizedBox.shrink()
                            : Container(
                                constraints: const BoxConstraints(maxWidth: 300),
                                padding: const EdgeInsets.fromLTRB(Sp.sm, 2, Sp.sm, Sp.sm),
                                child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: Fs.xs, color: C.muted, height: 1.35)),
                              ),
                      ),
                    ]),
                  ),
          );
        },
      );
}
