import 'dart:async';

import 'package:flutter/material.dart';

import 'package:solar_icons/solar_icons.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../logic/note_blocks.dart';
import '../kit.dart';
import '../mascot.dart';
import 'speech.dart';

class SpokenPart {
  const SpokenPart(this.start, this.end, this.text);
  final int start, end;
  final String text;
}

String spokenLang(String text) {
  final w = RegExp(r'[\p{L}]+', unicode: true).allMatches(text.toLowerCase()).take(400).map((m) => m[0]!).toList();
  int hits(Set<String> s) => w.where(s.contains).length;
  final es = hits(const {'el', 'la', 'los', 'las', 'de', 'que', 'y', 'en', 'un', 'una', 'es', 'por', 'con', 'para', 'del', 'se', 'más', 'como'});
  final en = hits(const {'the', 'of', 'and', 'to', 'in', 'is', 'that', 'it', 'for', 'with', 'are', 'this', 'on', 'as', 'an', 'be', 'by'});
  return (es - en).abs() < 2 ? Lang.code : (es > en ? 'es' : 'en');
}

List<SpokenPart> spokenParts(String text, {int from = 0, int? to}) {
  final out = <SpokenPart>[];
  for (final b in splitBlocks(text)) {
    final a = b.start < from ? from : b.start, z = to != null && b.end > to ? to : b.end;
    if (z <= a || const {BlockKind.front, BlockKind.fence, BlockKind.math, BlockKind.embed, BlockKind.rule, BlockKind.indented}.contains(b.kind)) continue;
    var t = speakable(text.substring(a, z), max: 1 << 30);
    if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t)) continue;
    while (t.length > 700) {
      final cut = t.lastIndexOf(RegExp(r'[.!?;]\s'), 700), at = cut > 200 ? cut + 1 : (t.lastIndexOf(' ', 700) > 0 ? t.lastIndexOf(' ', 700) : 700);
      out.add(SpokenPart(b.start, b.end, t.substring(0, at).trim()));
      t = t.substring(at).trim();
    }
    if (t.isNotEmpty) out.add(SpokenPart(b.start, b.end, t));
  }
  return out;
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
    final p = spokenParts(text, from: from, to: to);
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
      final whole = await TiqoVoice.say(parts[at].text, lang: _lang);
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
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (mascotOn) ...[ExcludeSemantics(child: Mascot(size: 30, mood: r.playing ? TiqoMood.talk : TiqoMood.idle)), const SizedBox(width: 6)],
                      Text('${r.at + 1} / ${r.parts.length}', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                      const SizedBox(width: 6),
                      IconBtn(SolarIconsOutline.skipPrevious, tip: tr('Previous paragraph', 'Párrafo anterior'), onTap: r.at == 0 ? null : () => r.skip(-1)),
                      IconBtn(r.playing ? IcF.pause : IcF.play, tip: r.playing ? tr('Pause', 'Pausa') : tr('Keep reading', 'Seguir leyendo'), color: C.text, onTap: r.toggle),
                      IconBtn(Ic.skipForward, tip: tr('Next paragraph', 'Párrafo siguiente'), onTap: r.at >= r.parts.length - 1 ? null : () => r.skip(1)),
                      IconBtn(Ic.x, tip: tr('Stop reading', 'Dejar de leer'), onTap: r.stop),
                    ]),
                  ),
          );
        },
      );
}
