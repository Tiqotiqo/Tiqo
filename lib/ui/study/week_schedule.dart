import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/vault.dart';
import '../kit.dart';
import '../../app/lang.dart';

final _dayNames = [tr('Monday', 'Lunes'), tr('Tuesday', 'Martes'), tr('Wednesday', 'Miércoles'), tr('Thursday', 'Jueves'), tr('Friday', 'Viernes'), tr('Saturday', 'Sábado'), tr('Sunday', 'Domingo')];

String _hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

class WeekSchedule extends StatelessWidget {
  const WeekSchedule({super.key, required this.subjects, required this.onOpen});
  final List<Subject> subjects;
  final ValueChanged<Subject> onOpen;

  @override
  Widget build(BuildContext context) {
    final slots = [
      for (final s in subjects)
        for (final sl in s.slots) (s, sl),
    ];
    if (slots.isEmpty) return const SizedBox.shrink();
    final days = slots.any((x) => x.$2.day >= 6) ? (slots.any((x) => x.$2.day == 7) ? 7 : 6) : 5;
    final first = (slots.map((x) => x.$2.start).reduce(min) ~/ 60) * 60;
    final last = ((slots.map((x) => x.$2.end).reduce(max) + 59) ~/ 60) * 60;
    final hours = max(1, (last - first) ~/ 60);
    const hourH = 54.0;
    const gutter = 46.0;
    const top = 10.0;
    final lanes = <(Subject, StudySlot), (int, int)>{};
    for (var d = 1; d <= 7; d++) {
      final day = slots.where((x) => x.$2.day == d).toList()..sort((a, b) => a.$2.start.compareTo(b.$2.start));
      var group = <(Subject, StudySlot)>[];
      var end = -1;
      void flush() {
        final ends = <int>[];
        final lane = <(Subject, StudySlot), int>{};
        for (final x in group) {
          var i = ends.indexWhere((e) => e <= x.$2.start);
          if (i < 0) {
            ends.add(x.$2.end);
            i = ends.length - 1;
          } else {
            ends[i] = x.$2.end;
          }
          lane[x] = i;
        }
        for (final x in group) {
          lanes[x] = (lane[x]!, ends.length);
        }
        group = [];
      }

      for (final x in day) {
        if (group.isNotEmpty && x.$2.start >= end) flush();
        group.add(x);
        end = max(end, x.$2.end);
      }
      if (group.isNotEmpty) flush();
    }
    final today = DateTime.now().weekday;
    final now = DateTime.now().hour * 60 + DateTime.now().minute;
    return Container(
      decoration: BoxDecoration(color: C.s3, borderRadius: BorderRadius.circular(R.lg), border: Border.all(color: C.line), boxShadow: kDepth),
      padding: const EdgeInsets.fromLTRB(Sp.md, Sp.md, Sp.md, Sp.lg),
      child: LayoutBuilder(builder: (context, c) {
        final colW = (c.maxWidth - gutter) / days;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const SizedBox(width: gutter),
            for (var d = 1; d <= days; d++)
              SizedBox(
                width: colW,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: d == today ? C.s6 : Colors.transparent, borderRadius: BorderRadius.circular(999)),
                    child: Text(colW < 90 ? _dayNames[d - 1].substring(0, 3) : _dayNames[d - 1],
                        maxLines: 1,
                        style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w600, color: d == today ? C.text : C.muted)),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: Sp.sm),
          SizedBox(
            height: hours * hourH + top,
            child: Stack(children: [
              for (var h = 0; h <= hours; h++)
                Positioned(
                  top: top + h * hourH,
                  left: 0,
                  right: 0,
                  child: Row(children: [
                    SizedBox(
                      width: gutter,
                      child: Transform.translate(
                        offset: const Offset(0, -7),
                        child: Text(_hm(first + h * 60), style: const TextStyle(fontSize: Fs.micro, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                    ),
                    Expanded(child: Container(height: 1, color: C.lineSoft)),
                  ]),
                ),
              for (var d = 1; d < days; d++)
                Positioned(top: top, bottom: 0, left: gutter + d * colW, child: Container(width: 1, color: C.lineSoft)),
              if (today <= days && now > first && now < last)
                Positioned(
                  top: top + (now - first) / 60 * hourH - 1,
                  left: gutter + (today - 1) * colW,
                  width: colW,
                  child: Container(height: 2, decoration: BoxDecoration(color: C.amber, borderRadius: BorderRadius.circular(1))),
                ),
              for (final (s, sl) in slots)
                if (sl.day <= days)
                  Positioned(
                    top: top + (sl.start - first) / 60 * hourH + 2,
                    left: gutter + (sl.day - 1) * colW + 3 + lanes[(s, sl)]!.$1 * (colW - 6) / lanes[(s, sl)]!.$2,
                    width: (colW - 6) / lanes[(s, sl)]!.$2 - (lanes[(s, sl)]!.$2 > 1 ? 3 : 0),
                    height: max(22.0, (sl.end - sl.start) / 60 * hourH - 4),
                    child: _Block(s: s, sl: sl, tight: (colW - 6) / lanes[(s, sl)]!.$2 < 64, onTap: () => onOpen(s)),
                  ),
            ]),
          ),
        ]);
      }),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.s, required this.sl, required this.onTap, this.tight = false});
  final bool tight;
  final Subject s;
  final StudySlot sl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Color(s.color);
    return Tooltip(
      message: '${s.name} · ${_hm(sl.start)}–${_hm(sl.end)}',
      waitDuration: const Duration(milliseconds: 400),
      child: Hover(
        onTap: onTap,
        r: R.sm,
        color: Color.alphaBlend(c.withValues(alpha: .16), C.s3),
        hoverColor: Color.alphaBlend(c.withValues(alpha: .26), C.s3),
        padding: tight ? const EdgeInsets.fromLTRB(6, 4, 3, 3) : const EdgeInsets.fromLTRB(10, 5, 6, 4),
        builder: (h) => LayoutBuilder(builder: (context, b) {
          final tall = b.maxHeight >= 38;
          final narrow = b.maxWidth < 96;
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 3, margin: EdgeInsets.only(right: tight ? 4 : 7), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
            Expanded(
              child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, maxHeight: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(s.name, maxLines: tall && !narrow ? 2 : 1, softWrap: !narrow, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: tight ? Fs.xxs : Fs.sm, fontWeight: FontWeight.w600, color: C.text, height: 1.25)),
                if (tall && b.maxWidth >= 52)
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(narrow ? _hm(sl.start) : '${_hm(sl.start)}–${_hm(sl.end)}', maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: Fs.micro, color: Color.lerp(c, C.text, .4), fontFeatures: const [FontFeature.tabularFigures()]))),
              ]))),
            ),
          ]);
        }),
      ),
    );
  }
}
