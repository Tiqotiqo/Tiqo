import 'package:flutter/material.dart';

import '../../app/icons.dart';
import '../../app/lang.dart';
import '../../data/app_state.dart';
import '../../data/vault.dart';
import '../../logic/plain.dart';
import '../common.dart';
import '../kit.dart';
import 'board_view.dart' show BoardPreview;
import 'live_card.dart';
import 'live_data.dart';

/// Todo lo que puede vivir en un tablero, por grupos.
List<(String, List<LiveRef>)> liveOptions() {
  final s = AppState.instance, v = Vault.instance;
  final subjects = v.subjects.values.toList();
  final tags = {for (final t in s.tasks.values) if (t.isOpen) ...t.tags}.toList()..sort();
  return [
    (
      tr('Tasks', 'Tareas'),
      [
        const LiveRef(LiveKind.week),
        for (final m in [SmartList.today, SmartList.inbox, SmartList.tomorrow, SmartList.all]) LiveRef.tasks(Sel.smart(m)),
        for (final l in s.activeLists) LiveRef.tasks(Sel.list(l.id)),
        for (final f in s.filters.keys) LiveRef.tasks(Sel.filter(f)),
        for (final t in tags.take(12)) LiveRef.tasks(Sel.tag(t)),
      ],
    ),
    (tr('Databases', 'Bases de datos'), [for (final d in v.dbs.values) LiveRef(LiveKind.db, d.id)]),
    (
      tr('What is coming', 'Lo que viene'),
      [
        const LiveRef(LiveKind.count, 'exam:'),
        for (final x in subjects) if (x.nextExam != null) LiveRef(LiveKind.count, 'exam:${x.id}'),
        for (final c in s.countdowns.values) LiveRef(LiveKind.count, 'countdown:${c.id}'),
      ],
    ),
    (tr('Numbers', 'Números'), [const LiveRef(LiveKind.stat, 'done'), const LiveRef(LiveKind.stat, 'focus')]),
    for (final x in subjects) (x.name, [LiveRef(LiveKind.topics, x.id), LiveRef(LiveKind.stat, 'study:${x.id}'), LiveRef(LiveKind.stat, 'grade:${x.id}')]),
  ].where((g) => g.$2.isNotEmpty).toList();
}

Future<LiveRef?> pickLive(BuildContext context) => showSqDialog<LiveRef>(context, width: 640, builder: (_) => const _Picker());

class _Picker extends StatefulWidget {
  const _Picker();

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _q = TextEditingController();
  late final _all = liveOptions();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = plain(_q.text.trim());
    final groups = [
      for (final (g, l) in _all)
        if (q.isEmpty || plain(g).contains(q)) (g, l) else (g, [for (final r in l) if (plain(r.title).contains(q)) r]),
    ].where((g) => g.$2.isNotEmpty).toList();
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 600;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(phone ? 20 : Sp.xl, phone ? Sp.sm : Sp.xl, phone ? 20 : Sp.xl, Sp.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Add something live', 'Añadir algo vivo'), style: const TextStyle(fontSize: Fs.xl, fontWeight: FontWeight.w600, color: C.text, letterSpacing: -.3)),
          const SizedBox(height: 2),
          Text(tr('It stays up to date and you can use it from the board.', 'Se mantiene al día y se usa desde el propio tablero.'), style: const TextStyle(fontSize: Fs.sm, color: C.faint)),
          const SizedBox(height: Sp.md),
          Field(
            controller: _q,
            hint: tr('Search lists, databases, subjects', 'Buscar listas, bases, asignaturas'),
            icon: Ic.search,
            autofocus: !phone,
            onChanged: (_) => setState(() {}),
            onSubmit: (_) {
              if (groups.isNotEmpty) Navigator.pop(context, groups.first.$2.first);
            },
          ),
        ]),
      ),
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: size.height * (phone ? .5 : .54)),
        child: groups.isEmpty
            ? Padding(padding: const EdgeInsets.all(Sp.x2), child: Text(tr('Nothing with that name', 'Nada con ese nombre'), textAlign: TextAlign.center, style: const TextStyle(fontSize: Fs.sm, color: C.faint)))
            : EdgeFade(
                child: LayoutBuilder(builder: (context, c) {
                  final side = phone ? 16.0 : Sp.xl - Sp.xs;
                  final cols = c.maxWidth > 520 ? 4 : (c.maxWidth > 420 ? 3 : 2);
                  final w = ((c.maxWidth - side * 2 - Sp.sm * (cols - 1)) / cols).floorToDouble();
                  return ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(side, 0, side, Sp.xl), children: [
                    for (final (g, l) in groups) ...[
                      Padding(padding: const EdgeInsets.fromLTRB(Sp.xs, Sp.md, Sp.xs, Sp.sm), child: Text(g, style: const TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w600, color: C.faint))),
                      Wrap(spacing: Sp.sm, runSpacing: Sp.sm, children: [for (final r in l) SizedBox(width: w, child: _Option(r, onTap: () => Navigator.pop(context, r)))]),
                    ],
                  ]);
                }),
              ),
      ),
    ]);
  }
}

class _Option extends StatelessWidget {
  const _Option(this.live, {required this.onTap});
  final LiveRef live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Hover(
        onTap: onTap,
        r: R.lg,
        scale: .97,
        padding: const EdgeInsets.all(Sp.xs),
        builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(R.md),
            child: ColoredBox(color: h ? C.s7 : C.s6, child: SizedBox(height: 84, child: RepaintBoundary(child: CustomPaint(painter: LivePreview(live))))),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 7, 6, 5),
            child: Row(children: [
              Icon(liveIcon(live), size: 13, color: C.faint),
              const SizedBox(width: 6),
              Expanded(child: Text(live.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: Fs.xs, fontWeight: FontWeight.w500, color: h ? C.text : C.text2))),
            ]),
          ),
        ]),
      );
}

class LivePreview extends CustomPainter {
  LivePreview(this.live);
  final LiveRef live;

  @override
  void paint(Canvas canvas, Size size) => paintLive(canvas, Offset.zero & size, live);

  @override
  bool shouldRepaint(LivePreview o) => o.live.fence != live.fence;
}

class BoardStart {
  const BoardStart(this.title, this.sub, this.make);
  final String title;
  final String sub;

  /// Nulo si la persona se echa atrás al elegir.
  final Future<(String, Map<String, dynamic>)?> Function(BuildContext context) make;

  Map<String, dynamic> get sample => _samples[title]!();
  static final _samples = <String, Map<String, dynamic> Function()>{};

  static List<BoardStart> all() {
    final v = Vault.instance;
    BoardStart of(String t, String sub, Map<String, dynamic> Function() f) {
      _samples[t] = f;
      return BoardStart(t, sub, (_) async => (t, f()));
    }

    final subs = v.subjects.values.toList();
    final hub = tr('Subject hub', 'Centro de una asignatura');
    if (subs.isNotEmpty) _samples[hub] = () => LiveBoards.subject(subs.first);
    return [
      of(tr('My week', 'Mi semana'), tr('Seven days, today and what is coming', 'Siete días, hoy y lo que viene'), LiveBoards.myWeek),
      if (subs.isNotEmpty)
        BoardStart(hub, tr('Topics, exam, tasks and notes together', 'Temas, examen, tareas y apuntes juntos'), (context) async {
          final id = subs.length == 1 ? subs.first.id : await pickSq<String>(context, tr('Which subject?', '¿Qué asignatura?'), [for (final s in subs) (s.id, s.name)], icon: Ic.student);
          final s = v.subjects[id];
          return s == null ? null : (s.name, LiveBoards.subject(s));
        }),
      of(tr('Mind map', 'Mapa mental'), tr('One idea and what hangs from it', 'Una idea y lo que cuelga de ella'), LiveBoards.mindMap),
      of(tr('Project plan', 'Plan de proyecto'), tr('Now, next and later', 'Ahora, después y más adelante'), LiveBoards.plan),
    ];
  }
}

/// Balda de tableros ya montados. Las vistas previas llevan los datos de verdad de quien mira.
class BoardShelf extends StatelessWidget {
  const BoardShelf({super.key, required this.onStart});
  final void Function(String title, Map<String, dynamic> canvas) onStart;

  @override
  Widget build(BuildContext context) {
    final all = BoardStart.all();
    return LayoutBuilder(builder: (context, c) {
      final phone = c.maxWidth < 560;
      final narrow = !phone && c.maxWidth < 860;
      final n = narrow ? 2 : all.length;
      final w = phone ? 220.0 : (c.maxWidth - Sp.lg * (n - 1)) / n;
      final tiles = [
        for (final (i, t) in all.indexed)
          Entrance(
            delay: Duration(milliseconds: 60 + i * 30),
            child: SizedBox(
              width: w,
              child: Hover(
                onTap: () async {
                  final r = await t.make(context);
                  if (r != null) onStart(r.$1, r.$2);
                },
                r: R.lg,
                scale: .98,
                color: C.s3,
                padding: const EdgeInsets.all(Sp.sm),
                builder: (h) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(R.md - 2),
                    child: SizedBox(
                      height: phone ? 124 : 140,
                      child: AnimatedScale(
                        scale: h ? 1.03 : 1,
                        duration: Mo.slow,
                        curve: Mo.settle,
                        child: Builder(builder: (_) {
                          final m = t.sample;
                          return RepaintBoundary(child: CustomPaint(painter: BoardPreview([for (final n in m['nodes'] as List) Map<String, dynamic>.from(n as Map)], [for (final e in m['edges'] as List) Map<String, dynamic>.from(e as Map)])));
                        }),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Sp.xs + 2, Sp.md, Sp.xs, Sp.xs),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.md, fontWeight: FontWeight.w600, color: C.text)),
                      const SizedBox(height: 2),
                      Text(narrow ? '${t.sub}\n' : t.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: Fs.xs, height: 1.35, color: C.faint)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ];
      if (narrow) return Wrap(spacing: Sp.lg, runSpacing: Sp.lg, children: tiles);
      final row = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, t) in tiles.indexed) ...[if (i > 0) SizedBox(width: phone ? Sp.sm : Sp.lg), t]]);
      return SingleChildScrollView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, child: IntrinsicHeight(child: row));
    });
  }
}
