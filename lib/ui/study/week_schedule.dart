import 'dart:math';

import 'package:flutter/material.dart';

import '../dots.dart' show pigment;
import '../../data/vault.dart';
import '../calendar/blocks.dart';
import '../common.dart';
import '../kit.dart';
import 'study_view.dart' show subjectIcon;
import '../../app/lang.dart';

final _dayNames = [tr('Monday', 'Lunes'), tr('Tuesday', 'Martes'), tr('Wednesday', 'Miércoles'), tr('Thursday', 'Jueves'), tr('Friday', 'Viernes'), tr('Saturday', 'Sábado'), tr('Sunday', 'Domingo')];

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
    final gutter = MediaQuery.sizeOf(context).width < 600 ? 38.0 : 46.0;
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
    final small = MediaQuery.sizeOf(context).width < 600;
    return Panel(
      r: R.xl,
      color: small ? null : (C.light ? C.s4 : C.s3),
      padding: EdgeInsets.all(small ? Sp.lg : Sp.xl),
      child: LayoutBuilder(builder: (context, c) {
        final colW = (c.maxWidth - gutter) / days;
        final slim = colW < 90;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SizedBox(width: gutter),
            for (var d = 1; d <= days; d++)
              SizedBox(
                width: colW,
                child: Center(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: colW < 60 ? 4 : 10, vertical: 4),
                    decoration: BoxDecoration(color: d == today ? C.s6 : Colors.transparent, borderRadius: BorderRadius.circular(R.pill)),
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
                        child: Text(fmtHour(first ~/ 60 + h), style: TextStyle(fontSize: Fs.micro, color: C.faint, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                    ),
                    const Spacer(),
                  ]),
                ),
              Positioned(top: 0, bottom: 0, right: 0, left: gutter, child: const RepaintBoundary(child: CustomPaint(painter: HourDots(hourH, inset: top)))),
              if (today <= days && now > first && now < last)
                Positioned(
                  top: top + (now - first) / 60 * hourH - 1,
                  left: gutter + (today - 1) * colW,
                  width: colW,
                  child: Container(height: 2, decoration: BoxDecoration(color: C.text, borderRadius: BorderRadius.circular(1))),
                ),
              for (final (s, sl) in slots)
                if (sl.day <= days)
                  Positioned(
                    top: top + (sl.start - first) / 60 * hourH + 2,
                    left: gutter + (sl.day - 1) * colW + 3 + lanes[(s, sl)]!.$1 * (colW - 6) / lanes[(s, sl)]!.$2,
                    width: (colW - 6) / lanes[(s, sl)]!.$2 - (lanes[(s, sl)]!.$2 > 1 ? 3 : 0),
                    height: max(22.0, (sl.end - sl.start) / 60 * hourH - 4),
                    child: _Block(s: s, sl: sl, slim: slim, tight: (colW - 6) / lanes[(s, sl)]!.$2 < 64, onTap: () => onOpen(s)),
                  ),
            ]),
          ),
        ]);
      }),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.s, required this.sl, required this.onTap, this.tight = false, this.slim = false});
  final bool slim;
  final bool tight;
  final Subject s;
  final StudySlot sl;
  final VoidCallback onTap;

  Widget _slim(Color c, bool h) => Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Color.alphaBlend(c.withValues(alpha: h ? .34 : .24), C.s3), borderRadius: BorderRadius.circular(R.sm)),
        child: Icon(subjectIcon(s), size: 16, color: C.ink(c)),
      );

  @override
  Widget build(BuildContext context) {
    final c = pigment(Color(s.color));
    return Tooltip(
      message: '${s.name} · ${fmtMinutes(sl.start)}–${fmtMinutes(sl.end)}',
      waitDuration: const Duration(milliseconds: 400),
      child: Hover(
        onTap: onTap,
        r: R.sm,
        scale: .99,
        color: Colors.transparent,
        hoverColor: Colors.transparent,
        builder: (h) => slim ? _slim(c, h) : BlockFace(title: s.name, time: tight ? fmtMinutes(sl.start) : '${fmtMinutes(sl.start)} – ${fmtMinutes(sl.end)}', color: c, tinted: true, hot: h, tight: tight),
      ),
    );
  }
}
