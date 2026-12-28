import 'dart:math';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/back_layer.dart';
import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../../app/icons.dart';
import '../dots.dart';
import '../glyph.dart';
import '../empty.dart';
import '../kit.dart';
import '../pickers.dart';
import '../stats/brush.dart' show paintStrokes;
import '../../mobile/m_kit.dart' show M, MRow, MRound;
import '../../app/lang.dart';
import '../today/day_sentence.dart' show SentenceFact, SentenceText;

const _glyphs = ['confetti', 'cake', 'plane', 'ring', 'student', 'beach', 'tree', 'heart', 'flag', 'calendar', 'rocket', 'baby', 'gift'];

class CountdownsView extends StatefulWidget {
  const CountdownsView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<CountdownsView> createState() => _CountdownsViewState();
}

class _CountdownsViewState extends State<CountdownsView> {
  Timer? _next;

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  void _wake(DateTime now, Iterable<Countdown> items) {
    _next?.cancel();
    final live = items.any((c) => c.hasTime && c.daysFrom(now) == 0);
    final at = live ? DateTime(now.year, now.month, now.day, now.hour, now.minute + 1) : DateTime(now.year, now.month, now.day + 1);
    _next = Timer(at.difference(now) + const Duration(milliseconds: 50), () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final wide = Nav.instance.wide;
    final today = DateTime.now();
    final items = s.countdowns.values.toList()
      ..sort((a, b) {
        final da = a.daysFrom(today), db = b.daysFrom(today);
        if ((da < 0) != (db < 0)) return da < 0 ? 1 : -1;
        return da.abs().compareTo(db.abs());
      });
    _wake(today, items);
    final next = items.where((c) => c.daysFrom(today) >= 0).firstOrNull;
    final left = next?.daysFrom(today) ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FabClaim(onTap: () => _edit(context, null)),
      PageHead(
        title: tr('Countdowns', 'Cuentas atrás'),
        sub: items.isEmpty ? tr('The dates that matter', 'Las fechas que importan') : '${items.length} ${items.length == 1 ? tr('date', 'fecha') : tr('dates', 'fechas')}',
        onMenu: widget.onMenu,
      ),
      if (next != null)
        Padding(
          padding: EdgeInsets.fromLTRB(pageSide(context), 0, pageSide(context), Sp.lg),
          child: SentenceText([
            TextSpan(text: tr('Next up, ', 'Lo próximo, '), style: SentenceText.grey),
            WidgetSpan(alignment: PlaceholderAlignment.middle, child: SentenceFact(icon: Ic.hourglass, text: next.title.isEmpty ? tr('Untitled', 'Sin título') : next.title, tint: C.text2, onTap: () => _edit(context, next))),
            TextSpan(text: left < 2 ? ', ' : tr(' in ', ' en '), style: SentenceText.grey),
            TextSpan(text: left == 0 ? tr('today', 'hoy') : (left == 1 ? tr('tomorrow', 'mañana') : tr('$left\u00A0days', '$left\u00A0días')), style: TextStyle(color: C.text, fontWeight: FontWeight.w700)),
            TextSpan(text: '.', style: SentenceText.grey),
          ]),
        ),
      Expanded(
        child: items.isEmpty
            ? EmptyHero(
                icon: Ic.hourglass,
                title: tr('Count the days', 'Cuenta los días'),
                body: tr('The dates that matter, always in sight.', 'Las fechas que importan, siempre a la vista.'),
                action: tr('New countdown', 'Nueva cuenta atrás'),
                onAction: () => _edit(context, null),
                examples: [
                  for (final (t, e, d) in [(tr('Birthday', 'Cumpleaños'), 'cake', 30), (tr('Trip', 'Viaje'), 'plane', 45), (tr('Exam', 'Examen'), 'student', 14), (tr('Holidays', 'Vacaciones'), 'beach', 90), (tr('Anniversary', 'Aniversario'), 'heart', 60)])
                    EmptyExample(t, () => _edit(context, null, title: t, emoji: e, days: d)),
                ],
              )
            : EdgeFade(
                bottom: 0,
                child: GridView.builder(
                padding: EdgeInsets.fromLTRB(wide ? Sp.xl + 2 : M.side, Sp.xs, wide ? Sp.xl + 2 : M.side, 120),
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 260, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, childAspectRatio: 1.15, mainAxisExtent: (wide ? 252 : 228) * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4)),
                itemCount: items.length + (wide || items.length.isOdd ? 1 : 0),
                itemBuilder: (_, j) {
                  final k = j;
                  if (k >= items.length) return NewTile(label: tr('New', 'Nueva'), onTap: () => _edit(context, null));
                  return _Card(key: ValueKey(items[k].id), c: items[k], onTap: () => _edit(context, items[k]));
                },
              ),
              ),
      ),
    ]);
  }

  Future<void> _edit(BuildContext context, Countdown? c, {String? title, String? emoji, int? days}) async {
    final s = AppState.instance;
    final titleC = TextEditingController(text: c?.title ?? title ?? '');
    var date = c?.date ?? dateOnly(addDays(DateTime.now(), days ?? 30));
    var yearly = c?.yearly ?? false;
    var glyph = c?.emoji ?? emoji ?? 'confetti';
    var color = c?.color ?? listColors[4];
    final r = await showSqDialog<String>(
      context,
      width: 460,
      scroll: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        return Padding(
          padding: const EdgeInsets.all(Sp.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c == null ? tr('New countdown', 'Nueva cuenta atrás') : tr('Edit countdown', 'Editar cuenta atrás'),
                style: TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w700, color: C.text, letterSpacing: -.4)),
            const SizedBox(height: Sp.lg),
            if (MediaQuery.sizeOf(ctx).width < 600)
              Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: Sp.lg),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(M.radius)),
                child: TextField(
                  controller: titleC,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => FocusScope.of(ctx).unfocus(),
                  style: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w600, color: C.text),
                  cursorColor: C.text,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: tr('What are you waiting for? Trip, birthday…', '¿Qué esperas? Viaje, cumple…'),
                    hintStyle: TextStyle(fontSize: Fs.lg, fontWeight: FontWeight.w500, color: C.dim),
                  ),
                ),
              )
            else
              Field(controller: titleC, autofocus: c == null, hint: tr('Title: "Trip to Rome", "Ana\'s birthday"…', 'Título: «Viaje a Roma», «Cumple de Ana»…'), onSubmit: (_) => FocusScope.of(ctx).unfocus()),
            const SizedBox(height: Sp.md),
            if (MediaQuery.sizeOf(ctx).width < 600) ...[
              const SizedBox(height: Sp.xs),
              ClipRRect(
                borderRadius: BorderRadius.circular(M.radius),
                child: ColoredBox(
                  color: M.card2,
                  child: Column(children: [
                    MRow(icon: Ic.calendar, color: C.text2, title: tr('Date', 'Fecha'), value: DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(date), onTap: () async {
                      final d = await pickDateSq(context: ctx, firstDate: DateTime(1900), lastDate: DateTime(2200), initialDate: date);
                      if (d != null) set(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
                    }),
                    Padding(padding: EdgeInsets.only(left: 56), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))),
                    MRow(
                      icon: Ic.clock,
                      color: C.text2,
                      title: tr('Time', 'Hora'),
                      value: c0HasTime(date) ? fmtTime(date) : tr('No time', 'Sin hora'),
                      trailing: c0HasTime(date) ? MRound(Ic.x, size: 30, fill: M.card, tip: tr('Remove time', 'Quitar hora'), onTap: () => set(() => date = DateTime(date.year, date.month, date.day))) : null,
                      chevron: !c0HasTime(date),
                      onTap: () async {
                        final t = await pickTimeSq(context: ctx, initialTime: c0HasTime(date) ? TimeOfDay.fromDateTime(date) : const TimeOfDay(hour: 9, minute: 0));
                        if (t != null) set(() => date = DateTime(date.year, date.month, date.day, t.hour, t.minute));
                      },
                    ),
                    Padding(padding: EdgeInsets.only(left: 56), child: SizedBox(height: 1, width: double.infinity, child: ColoredBox(color: M.sep))),
                    MRow(icon: Ic.repeat, color: C.text2, title: tr('Every year', 'Cada año'), trailing: Toggle(yearly, (v) => set(() => yearly = v)), onTap: () => set(() => yearly = !yearly)),
                  ]),
                ),
              ),
            ] else
            Row(children: [
              Btn(DateFormat(Lang.es ? 'd MMM y' : 'MMM d, y', Lang.code).format(date), icon: Ic.calendar, onTap: () async {
                final d = await pickDateSq(context: ctx, firstDate: DateTime(1900), lastDate: DateTime(2200), initialDate: date);
                if (d != null) set(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
              }),
              const SizedBox(width: Sp.sm),
              Btn(c0HasTime(date) ? fmtTime(date) : tr('Time', 'Hora'), icon: Ic.clock, ghost: !c0HasTime(date), onTap: () async {
                final t = await pickTimeSq(context: ctx, initialTime: c0HasTime(date) ? TimeOfDay.fromDateTime(date) : const TimeOfDay(hour: 9, minute: 0));
                if (t != null) set(() => date = DateTime(date.year, date.month, date.day, t.hour, t.minute));
              }),
              if (c0HasTime(date)) IconBtn(Ic.x, tip: tr('Remove time', 'Quitar hora'), size: 28, iconSize: 14, onTap: () => set(() => date = DateTime(date.year, date.month, date.day))),
              const Spacer(),
              Text(tr('Every year', 'Cada año'), style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2)),
              const SizedBox(width: Sp.sm),
              Toggle(yearly, (v) => set(() => yearly = v)),
            ]),
            const SizedBox(height: Sp.lg),
            GlyphPicker(value: glyph, color: C.ink(Color(color)), onChanged: (k) => set(() => glyph = k), keys: _glyphs),
            const SizedBox(height: Sp.md),
            ColorDots(value: color, onChanged: (v) => set(() => color = v)),
            const SizedBox(height: Sp.xl),
            Row(children: [
              if (c != null) Btn(tr('Delete', 'Borrar'), icon: Ic.trash2, ghost: true, danger: true, onTap: () => Navigator.pop(ctx, 'delete')),
              const Spacer(),
              Btn(c == null ? tr('Create', 'Crear') : tr('Save', 'Guardar'), primary: true, onTap: () => Navigator.pop(ctx, 'ok')),
            ]),
          ]),
        );
      }),
    );
    final title0 = titleC.text.trim();
    if (r == 'ok') {
      final x = c ?? Countdown(id: newId(), title: '', date: date);
      x
        ..title = title0
        ..date = date
        ..yearly = yearly
        ..emoji = glyph
        ..color = color;
      s.saveCountdown(x);
    } else if (r == 'delete' && c != null) {
      s.deleteCountdown(c);
      // ignore: use_build_context_synchronously
      toast(context, tr('Countdown deleted', 'Cuenta atrás borrada'), undo: true, many: (n) => n == 1 ? tr('Countdown deleted', 'Cuenta atrás borrada') : tr('$n countdowns deleted', '$n cuentas atrás borradas'));
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.c, required this.onTap});
  final Countdown c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = c.daysFrom(now);
    final date = c.nextDate(now);
    final color = pigment(Color(c.color));
    final n = days.abs();
    final unit = days > 0 ? (n == 1 ? tr('day', 'día') : tr('days', 'días')) : (n == 1 ? tr('day since', 'día desde') : tr('days since', 'días desde'));
    final when = DateFormat(calDays(now, date).abs() < 330 ? (Lang.es ? 'd MMM' : 'MMM d') : (Lang.es ? 'd MMM y' : 'MMM d, y'), Lang.code).format(date).replaceAll('.', '');
    return Hover(
      onTap: onTap,
      r: MediaQuery.sizeOf(context).width < 600 ? M.radius : R.xl,
      color: MediaQuery.sizeOf(context).width < 600 ? M.card : (C.light ? C.s3 : C.s1),
      hoverColor: C.hover,
      scale: .98,
      depth: true,
      builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: CountCover(c: c, past: days < 0)),
        Padding(padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.lg, Sp.lg), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Glyph(c.emoji, color: days < 0 ? C.faint : color, size: 20),
          const SizedBox(width: Sp.sm),
          Expanded(
            child: LayoutBuilder(builder: (context, b) {
              final title = c.title.isEmpty ? tr('Untitled', 'Sin título') : c.title;
              final style = TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md, height: 1.3);
              final word = TextPainter(text: TextSpan(text: title.split(RegExp(r'\s+')).reduce((a, b) => a.length >= b.length ? a : b), style: DefaultTextStyle.of(context).style.merge(style)), textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context))..layout();
              final k = word.width <= b.maxWidth ? 1.0 : max(.8, (b.maxWidth - 1) / word.width);
              word.dispose();
              return Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: style.copyWith(fontSize: Fs.md * k, height: 1.3 / k));
            }),
          ),
          if (c.yearly) Tooltip(message: tr('Every year', 'Cada año'), child: Icon(Ic.repeat, size: 14, color: C.faint)),
        ]),
        const SizedBox(height: Sp.sm),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Text(days == 0 ? tr('Today', 'Hoy') : '$n',
                  maxLines: 1, style: TextStyle(fontSize: 56, fontWeight: FontWeight.w700, color: days < 0 ? C.muted : C.text, letterSpacing: -2.4, height: 1, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          const SizedBox(width: Sp.sm),
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.xs),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (days != 0) Text(unit, maxLines: 1, style: TextStyle(fontSize: Fs.sm, height: 1.25, color: C.text2, fontWeight: FontWeight.w600)),
              Text(c.hasTime ? _left(c, now) : when, maxLines: 1, style: TextStyle(fontSize: Fs.xs, height: 1.25, color: C.faint, fontWeight: FontWeight.w500, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
          ),
        ]),
        const SizedBox(height: Sp.md),
        DotCount(days, color: days < 0 ? Color.lerp(color, C.s3, .55)! : color),
        ])),
      ]),
    );
  }
}

class CountCover extends StatelessWidget {
  const CountCover({super.key, required this.c, this.past = false});
  final Countdown c;
  final bool past;

  static int styleOf(String glyph) => switch (glyph) {
        'plane' || 'rocket' || 'flag' || 'tree' || 'student' => 0,
        'beach' || 'ring' || 'heart' || 'baby' => 2,
        _ => 1,
      };

  @override
  Widget build(BuildContext context) {
    final r = Radius.circular(MediaQuery.sizeOf(context).width < 600 ? M.radius : R.xl);
    final tone = pigment(Color(c.color));
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(top: r),
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _CoverPainter(past ? Color.lerp(tone, C.slate, .7)! : tone, styleOf(c.emoji), c.id.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0xffffff), C.light),
          ),
        ),
      ),
    );
  }
}

class _CoverPainter extends CustomPainter {
  const _CoverPainter(this.tone, this.style, this.seed, this.light);
  final Color tone;
  final int style, seed;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) => paintStrokes(canvas, size, tone, style, seed);

  @override
  bool shouldRepaint(_CoverPainter o) => o.tone != tone || o.style != style || o.seed != seed || o.light != light;
}

bool c0HasTime(DateTime d) => d.hour != 0 || d.minute != 0;

String _left(Countdown c, DateTime now) {
  final d = c.nextDate(now);
  final at = DateTime(d.year, d.month, d.day, c.date.hour, c.date.minute);
  final hm = fmtTime(at);
  if (!c0HasTime(c.date)) return dateOnly(at) == dateOnly(now) ? tr('Today', 'Hoy') : DateFormat('EEEE', Lang.code).format(at);
  if (dateOnly(at) != dateOnly(now)) return hm;
  final diff = at.difference(now);
  if (diff.isNegative) return tr('It was at $hm', 'Era a las $hm');
  if (diff.inMinutes < 60) return tr('In ${diff.inMinutes} min', 'En ${diff.inMinutes} min');
  return tr('In ${diff.inHours} h ${diff.inMinutes % 60} min', 'En ${diff.inHours} h ${diff.inMinutes % 60} min');
}
