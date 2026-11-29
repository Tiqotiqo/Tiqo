import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/nav.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../common.dart';
import '../../app/icons.dart';
import '../glyph.dart';
import '../empty.dart';
import '../kit.dart';
import '../pickers.dart';

const _glyphs = ['confetti', 'cake', 'plane', 'ring', 'student', 'beach', 'tree', 'heart', 'flag', 'calendar', 'rocket', 'baby', 'gift'];

class CountdownsView extends StatelessWidget {
  const CountdownsView({super.key, this.onMenu});
  final VoidCallback? onMenu;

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
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Cuentas atrás',
        sub: items.isEmpty ? null : '${items.length} ${items.length == 1 ? 'fecha' : 'fechas'}',
        onMenu: onMenu,
      ),
      Expanded(
        child: items.isEmpty
            ? EmptyHero(
                icon: Ic.hourglass,
                title: 'Cuenta los días',
                body: 'Las fechas que importan, siempre a la vista.',
                action: 'Nueva cuenta atrás',
                onAction: () => _edit(context, null),
                examples: [
                  for (final (t, e, d) in const [('Cumpleaños', 'cake', 30), ('Viaje', 'plane', 45), ('Examen', 'student', 14), ('Vacaciones', 'beach', 90), ('Aniversario', 'heart', 60)])
                    EmptyExample(t, () => _edit(context, null, title: t, emoji: e, days: d)),
                ],
              )
            : GridView.builder(
                padding: EdgeInsets.fromLTRB(wide ? Sp.xl + 2 : Sp.md, Sp.xs, wide ? Sp.xl + 2 : Sp.md, 120),
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 260, mainAxisSpacing: Sp.md, crossAxisSpacing: Sp.md, childAspectRatio: 1.15, mainAxisExtent: (wide ? 210 : 184) * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4)),
                itemCount: items.length + 1,
                itemBuilder: (_, i) => i == 0
                    ? NewTile(label: 'Nueva', onTap: () => _edit(context, null))
                    : Entrance(delay: Duration(milliseconds: (i > 12 ? 12 : i) * 40), child: _Card(c: items[i - 1], onTap: () => _edit(context, items[i - 1]))),
              ),
      ),
    ]);
  }

  Future<void> _edit(BuildContext context, Countdown? c, {String? title, String? emoji, int? days}) async {
    final s = AppState.instance;
    final titleC = TextEditingController(text: c?.title ?? title ?? '');
    var date = c?.date ?? addDays(DateTime.now(), days ?? 30);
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
            Text(c == null ? 'Nueva cuenta atrás' : 'Editar cuenta atrás',
                style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
            const SizedBox(height: Sp.lg),
            Field(controller: titleC, autofocus: c == null, hint: 'Título: «Viaje a Roma», «Cumple de Ana»…'),
            const SizedBox(height: Sp.md),
            Row(children: [
              Btn(DateFormat('d MMMM y', 'es').format(date), icon: Ic.calendar, onTap: () async {
                final d = await pickDateSq(context: ctx, firstDate: DateTime(1900), lastDate: DateTime(2200), initialDate: date);
                if (d != null) set(() => date = d);
              }),
              const Spacer(),
              const Text('Cada año', style: TextStyle(fontSize: Fs.sm, fontWeight: FontWeight.w500, color: C.text2)),
              const SizedBox(width: Sp.sm),
              Toggle(yearly, (v) => set(() => yearly = v)),
            ]),
            const SizedBox(height: Sp.lg),
            GlyphPicker(value: glyph, color: Color(color), onChanged: (k) => set(() => glyph = k), keys: _glyphs),
            const SizedBox(height: Sp.md),
            ColorDots(value: color, onChanged: (v) => set(() => color = v)),
            const SizedBox(height: Sp.xl),
            Row(children: [
              if (c != null) Btn('Borrar', icon: Ic.trash2, ghost: true, danger: true, onTap: () => Navigator.pop(ctx, 'delete')),
              const Spacer(),
              Btn(c == null ? 'Crear' : 'Guardar', primary: true, onTap: () => Navigator.pop(ctx, 'ok')),
            ]),
          ]),
        );
      }),
    );
    final title0 = titleC.text.trim();
    if (r == 'ok' && title0.isNotEmpty) {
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
      if (context.mounted) toast(context, 'Borrada', undo: true);
    }
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.c, required this.onTap});
  final Countdown c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final days = c.daysFrom(now);
    final date = c.nextDate(now);
    final color = Color(c.color);
    final n = days.abs();
    final near = days > 0 && days <= 30 ? (30 - days) / 30 : (days == 0 ? 1.0 : 0.0);
    return Hover(
      onTap: onTap,
      r: R.lg,
      color: C.s3,
      hoverColor: C.hover,
      scale: .98,
      depth: true,
      padding: const EdgeInsets.all(Sp.lg),
      builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Page(date: date, color: color),
          const Spacer(),
          if (days == 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: C.amber.withValues(alpha: .14), borderRadius: BorderRadius.circular(999)),
              child: const Text('Hoy', style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.amber)),
            )
          else
            Glyph(c.emoji, color: h ? color : C.faint, size: 16),
        ]),
        const Spacer(),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Flexible(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Text(days == 0 ? '¡Hoy!' : '$n',
                  style: TextStyle(fontSize: 44, fontWeight: FontWeight.w700, color: days == 0 ? C.amber : (days < 0 ? color.withValues(alpha: .6) : color), letterSpacing: -1.5, height: 1, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          const SizedBox(width: 6),
          if (days != 0)
            Flexible(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(days > 0 ? (n == 1 ? 'día' : 'días') : (n == 1 ? 'día desde' : 'días desde'),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontWeight: FontWeight.w500)),
              ),
            ),
          const Spacer(),
          if (c.yearly) const Padding(padding: EdgeInsets.only(bottom: 6), child: Tooltip(message: 'Cada año', child: Icon(Ic.repeat, size: 13, color: C.faint))),
        ]),
        const SizedBox(height: Sp.sm),
        Text(c.title.isEmpty ? 'Sin título' : c.title,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: C.text, fontSize: Fs.md, height: 1.25)),
        const SizedBox(height: Sp.md),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: SizedBox(
            height: 3,
            child: Stack(children: [
              const Positioned.fill(child: ColoredBox(color: C.s5)),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: near),
                duration: Mo.panel,
                curve: Mo.settle,
                builder: (_, v, __) => Positioned.fill(
                  child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: v, heightFactor: 1, child: ColoredBox(color: color.withValues(alpha: .85)))),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.date, required this.color});
  final DateTime date;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 52,
        decoration: sqBox(color: C.s5, r: R.md - 2, border: C.line),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            height: 18,
            alignment: Alignment.center,
            color: color.withValues(alpha: .22),
            child: Text(DateFormat('MMM', 'es').format(date).replaceAll('.', '').toUpperCase(),
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color, letterSpacing: .6, height: 1)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('${date.day}',
                style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, height: 1.1, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
      );
}
