import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../app/icons.dart';
import '../../app/nav.dart';
import '../../app/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../logic/stats.dart';
import '../common.dart';
import '../kit.dart';

const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _tab = [FontFeature.tabularFigures()];

String _hm(int m) => m < 60 ? '$m min' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';

class StatsView extends StatefulWidget {
  const StatsView({super.key, this.onMenu});
  final VoidCallback? onMenu;

  @override
  State<StatsView> createState() => _StatsViewState();
}

class _StatsViewState extends State<StatsView> {
  int _days = 7;

  String get _period => switch (_days) { 7 => 'esta semana', 30 => 'estos 30 días', 90 => 'estos 90 días', _ => 'este año' };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tq = Tq.of(context);
    final st = Stats(s, _days);
    final labels = _days <= 7 ? [for (var i = 0; i < _days; i++) weekdayShort[st.from.add(Duration(days: i)).weekday - 1]] : null;
    final prioNames = ['Sin prioridad', 'Baja', 'Media', 'Alta'];
    final onTime = st.done.isEmpty ? null : (st.onTime / st.done.length * 100).round();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PageHead(
        title: 'Estadísticas',
        sub: 'Lo que has hecho $_period y cuándo rindes más',
        onMenu: widget.onMenu,
        actions: [
          SizedBox(
            width: 300,
            child: SegTabs<int>(
              dense: true,
              items: const [(7, '7 días', null), (30, '30 días', null), (90, '90 días', null), (365, 'Año', null)],
              value: _days,
              onChanged: (v) => setState(() => _days = v),
            ),
          ),
        ],
      ),
      Expanded(
        child: EdgeFade(
          top: 0,
          bottom: 48,
          child: LayoutBuilder(builder: (context, c) {
            final pad = c.maxWidth > 700 ? Sp.xl + 2 : Sp.md;
            final wide = c.maxWidth - pad * 2 >= 820;
            Widget two(Widget a, Widget b, {int fa = 1, int fb = 1}) => wide
                ? IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(flex: fa, child: a),
                      const SizedBox(width: Sp.md),
                      Expanded(flex: fb, child: b),
                    ]),
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, const SizedBox(height: Sp.md), b]);

            return ListView(
              padding: EdgeInsets.fromLTRB(pad, Sp.xs, pad, 120),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (st.overdue > 0) ...[_Overdue(n: st.overdue), const SizedBox(height: Sp.md)],

                      two(
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const _Label('Tareas completadas'),
                            const SizedBox(height: Sp.sm),
                            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                              Text('${st.done.length}', style: const TextStyle(fontSize: Fs.x3, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -1, height: 1, fontFeatures: _tab)),
                              const SizedBox(width: Sp.sm),
                              Flexible(
                                child: Text('${st.avgPerDay.toStringAsFixed(1)} al día · ${st.created} creadas',
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.faint, fontFeatures: _tab)),
                              ),
                            ]),
                            const SizedBox(height: Sp.xl),
                            _Bars(values: st.perDay, color: C.text2, labels: labels, highlight: _days - 1, height: 168, average: true),
                          ]),
                        ),
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            const _Label('De un vistazo'),
                            const SizedBox(height: Sp.xs),
                            _KeyRow(icon: Ic.clockCheck, label: 'A tiempo', value: onTime == null ? '—' : '$onTime %'),
                            _KeyRow(icon: Ic.timer, label: 'Focus', value: _hm(st.focusTotal)),
                            _KeyRow(icon: Ic.lightning, label: 'Racha', value: '${st.streak} ${st.streak == 1 ? 'día' : 'días'}', hint: 'Mejor: ${st.bestStreak}'),
                            _KeyRow(icon: Ic.flame, label: 'Hábitos cumplidos', value: '${(st.habitRate * 100).round()} %'),
                            _KeyRow(icon: Ic.trophy, label: 'Nivel ${st.level}', value: '${st.score} pts', last: true),
                          ]),
                        ),
                        fa: 3,
                        fb: 2,
                      ),
                      const SizedBox(height: Sp.md),

                      two(
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _Head('Focus por día', trailing: _hm(st.focusTotal)),
                            const SizedBox(height: Sp.lg),
                            _Bars(values: st.focusPerDay, color: C.amber, labels: labels, highlight: _days - 1, unit: ' min', height: 132),
                          ]),
                        ),
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _Head('Cuándo rindes más',
                                sub: st.done.isEmpty ? 'Completa tareas para ver tu ritmo.' : 'Tu mejor día es el ${_weekdays[st.bestWeekday]}; tu mejor hora, las ${st.bestHour}:00.'),
                            const SizedBox(height: Sp.lg),
                            _Bars(values: st.byWeekday, color: C.blue, labels: weekdayShort, highlight: st.done.isEmpty ? -1 : st.bestWeekday, height: 132),
                          ]),
                        ),
                      ),
                      const SizedBox(height: Sp.md),

                      if (st.done.isNotEmpty) ...[
                        _Card(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const _Head('Por hora del día'),
                            const SizedBox(height: Sp.lg),
                            _Bars(values: st.byHour, color: C.blue, labels: [for (var h = 0; h < 24; h++) h % 3 == 0 ? '$h' : ''], highlight: st.bestHour, height: 96),
                          ]),
                        ),
                        const SizedBox(height: Sp.md),
                      ],

                      _Card(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          _Head('Último año', trailing: '${st.year.values.fold<int>(0, (a, b) => a + b)} completadas'),
                          const SizedBox(height: Sp.lg),
                          _YearHeat(data: st.year, today: st.today, color: C.green, empty: C.s4),
                        ]),
                      ),
                      const SizedBox(height: Sp.md),

                      if (st.done.isNotEmpty) ...[
                        LayoutBuilder(builder: (context, cc) {
                          final cards = [
                            _Card(child: _Ranking(title: 'Por lista', m: st.byList, total: st.done.length, color: (n) => s.lists.values.where((l) => l.name == n).firstOrNull?.colorValue ?? tq.accent)),
                            _Card(
                              child: _Ranking(
                                title: 'Por prioridad',
                                m: {for (var i = 3; i >= 0; i--) if (st.byPriority[i] > 0) prioNames[i]: st.byPriority[i]},
                                total: st.done.length,
                                sorted: false,
                                color: (n) => priorityColor(Priority.values[prioNames.indexOf(n)], C.dim),
                              ),
                            ),
                            if (st.byTag.isNotEmpty)
                              _Card(child: _Ranking(title: 'Por etiqueta', m: {for (final e in st.byTag.entries) '#${e.key}': e.value}, total: st.done.length, color: (n) => tagColor(n.substring(1)))),
                          ];
                          final cols = cc.maxWidth >= 820 ? cards.length : (cc.maxWidth >= 540 ? 2 : 1);
                          final w = (cc.maxWidth - Sp.md * (cols - 1)) / cols;
                          return Wrap(spacing: Sp.md, runSpacing: Sp.md, children: [for (final x in cards) SizedBox(width: w, child: x)]);
                        }),
                        const SizedBox(height: Sp.md),
                      ],

                      if (st.estimateMin > 0) ...[
                        _Card(
                          child: Row(children: [
                            const Icon(Ic.hourglass, size: 18, color: C.faint),
                            const SizedBox(width: Sp.md),
                            Expanded(
                              child: Text(
                                'Estimaste ${_hm(st.estimateMin)} y registraste ${_hm(st.realMin)} de Focus. '
                                '${st.realMin > st.estimateMin * 1.2 ? 'Sueles tardar más de lo que calculas.' : (st.realMin < st.estimateMin * .8 ? 'Vas más rápido de lo que calculas.' : 'Tus estimaciones van bien.')}',
                                style: const TextStyle(fontSize: Fs.sm, color: C.text2, height: 1.45),
                              ),
                            ),
                          ]),
                        ),
                        const SizedBox(height: Sp.md),
                      ],

                      _Card(
                        padding: const EdgeInsets.fromLTRB(Sp.lg, Sp.md, Sp.sm, Sp.sm),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            const Expanded(child: _Label('Lo hecho')),
                            Btn('Copiar resumen', icon: Ic.copy, dense: true, ghost: true, onTap: () {
                              Clipboard.setData(ClipboardData(text: s.summary(st.from, st.today.add(const Duration(days: 1)))));
                              toast(context, 'Resumen copiado');
                            }),
                          ]),
                          const SizedBox(height: Sp.xs),
                          if (st.done.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: Sp.xl),
                              child: Text('Aún no has completado nada en este periodo.', textAlign: TextAlign.center, style: TextStyle(color: C.faint, fontSize: Fs.sm)),
                            ),
                          for (final t in st.done.take(80))
                            SizedBox(
                              height: 36,
                              child: Padding(
                                padding: const EdgeInsets.only(right: Sp.sm),
                                child: Row(children: [
                                  Icon(IcF.circleCheck, size: 15, color: s.colorOf(t)),
                                  const SizedBox(width: Sp.md),
                                  Expanded(child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.sm, color: C.text2))),
                                  const SizedBox(width: Sp.md),
                                  Text(DateFormat('d MMM', 'es').format(t.completedAt!), style: const TextStyle(color: C.faint, fontSize: Fs.xs, fontFeatures: _tab)),
                                ]),
                              ),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = const EdgeInsets.all(Sp.lg + 2)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Panel(padding: padding, r: R.lg, color: C.s3, child: child);
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text));
}
